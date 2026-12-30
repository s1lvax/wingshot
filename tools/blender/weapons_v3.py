"""WINGSHOT kinetic prototypes. Author positions in mm (forward, right, up).
Run in Blender 4.5 with -- <id> <preview|bake|far|render> <scratch> <pictures>.
Run pack_weapons_v3.py after bake and before render. Cycles CPU only.

All drawing functions work in the rest assembly. Each rigid group has one
datum, even when it contains many disconnected solids. Godot axes in notes.
"""
import json
import math
import sys
from pathlib import Path
from math import cos, sin, tau, pi

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import delaunay_2d_cdt

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import wskit as K
from weapons_v3_finish import palette, LABELS

asset, mode, scratch, pictures = sys.argv[sys.argv.index('--') + 1:]
if asset not in LABELS or mode not in ('preview', 'bake', 'far', 'render'):
    raise ValueError(f'Expected one of {tuple(LABELS)} and preview, bake, far or render')
if mode in ('preview', 'render'):
    Path(pictures).mkdir(parents=True, exist_ok=True)
work = Path(scratch).resolve() / (asset + '-carbon')
pictures = Path(pictures).resolve()
out = HERE.parents[1] / 'assets/models/weapons'
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.world = bpy.data.worlds.new('Studio')
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.render.threads_mode = 'FIXED'
scene.render.threads = 4
SIDES = (-1, 1)
group = 'body'
parts = {'body': (0, 0, 0)}
notes, parents, anchors, entries = {}, {}, {}, []
surfaces = {}


def material(name):
    if name not in surfaces:
        color, metal, rough, glow = palette('carbon')[name]
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        b = K._principled(mat)
        rgb = tuple(color) + (1,)
        b.inputs['Base Color'].default_value = rgb
        b.inputs['Metallic'].default_value = metal
        b.inputs['Roughness'].default_value = rough
        if glow:
            b.inputs['Emission Color'].default_value = rgb
            b.inputs['Emission Strength'].default_value = glow
        if name == 'window':
            b.inputs['Alpha'].default_value = .23
        surfaces[name] = mat
    return surfaces[name]


def part(name='body', pivot=None, motion='', parent=None):
    global group
    group = name
    if pivot is not None:
        parts[name] = pivot
        notes[name] = motion
        if parent:
            parents[name] = parent


def xyz(p):
    x, y, z = p
    return Vector((-x, y, z)) * .001


def solid(verts, faces, mat, r=0, seg=2, density=1., smooth=False):
    """Build watertight solids, including the inside walls of milled apertures."""
    p = xyz(parts[group])
    me = bpy.data.meshes.new(mat)
    me.from_pydata([xyz(v) - p for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    if not all(e.is_manifold for e in bm.edges):
        raise ValueError(f'Open solid {group} {mat} {verts[:4]}')
    if bm.calc_volume(signed=True) <= 0:
        raise ValueError(f'Inside out solid {group} {mat} {verts[:4]}')
    bm.to_mesh(me)
    bm.free()
    me.update()
    ob = bpy.data.objects.new(group + '_' + mat, me)
    scene.collection.objects.link(ob)
    ob.location = p
    me.materials.append(material(mat))
    me.polygons.foreach_set('use_smooth', np.ones(len(me.polygons), bool))
    if not smooth:
        me.set_sharp_from_angle(angle=.64)
    if r:
        m = ob.modifiers.new('Rolled edge', 'BEVEL')
        m.width, m.segments, m.angle_limit = .001*r, seg, .66
        m.harden_normals = True
        n = ob.modifiers.new('Milled flats', 'WEIGHTED_NORMAL')
        n.keep_sharp = True
        n.weight = 55
    entries.append((ob, group, density))
    return ob


def rect(x, z, w, h):
    return [(x+u*w/2, z+v*h/2) for u, v in [(-1,-1), (1,-1), (1,1), (-1,1)]]


def fillet(poly, amount=3, seg=3):
    """Quadratic runouts in profile, independent of edge chamfer."""
    result = []
    for i, b in enumerate(poly):
        a, b, c = map(Vector, (poly[i-1], b, poly[(i+1) % len(poly)]))
        u, v = a-b, c-b
        d = min(u.length*.47, v.length*.47, amount)
        for t in range(seg+1):
            k = t / seg
            result.append(tuple(b + d*((1-k)**2*u.normalized() + k*k*v.normalized())))
    return result


def slot(x, z, w, h, slope=0, corner=None):
    d = min(w, h)*.5 if corner is None else corner
    return [(a + (b-z)*slope, b) for a,b in fillet(rect(x,z,w,h), d, 4)]


def plate(poly, y, d, mat, r=1, holes=(), axis=1, seg=2, density=1., rounding=0):
    """Profile extrusion along any principal axis with actual through cuts. d may be d(a, b): a wedge."""
    thick = d if callable(d) else lambda a,b: d
    loops = [fillet(poly, rounding) if rounding else poly, *holes]
    verts, faces, contours = [], [], []
    for k, loop in enumerate(loops):
        area = sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(loop, loop[1:]+loop[:1]))
        loop = loop[::-1] if (area < 0) != bool(k) else loop
        contours.append([Vector((a,b,0)) for a,b in loop])
        start = len(verts)
        for i, (a, b) in enumerate(loop):
            v = [a,b]
            v.insert(axis, y-thick(a,b)/2)
            verts.append(v)
            j = start+(i+1)%len(loop)
            faces.append((start+i, j))
    n = len(verts)
    faces = [(a,b,b+n,a+n) for a,b in faces]
    for v in verts[:n]:
        u = v.copy()
        u[axis] = 2*y - v[axis]
        verts.append(u)
    if len(loops) > 1:
        points = [v.xy for loop in contours for v in loop]
        paths = []
        for loop in contours:
            start = sum(map(len,paths))
            ids = list(range(start,start+len(loop)))
            paths.append(ids[::-1] if paths else ids)
        _, _, cap, ids, _, inside = delaunay_2d_cdt(points, [], paths, 4, .0001)
        cap = [tuple(ids[i][0] for i in f) for f, source in zip(cap,inside) if source == [0]]
        faces += cap + [tuple(i+n for i in tri) for tri in cap]
    else:
        faces.extend([list(range(n)), list(range(n, 2*n))])
    return solid(verts, faces, mat, r, seg, density)


def box(x,y,z,w,d,h,mat,r=.5,seg=2,**kw):
    return plate(rect(x,z,w,h),y,d,mat,r,seg=seg,**kw)


def lathe(at, profile, mat, axis=0, n=32, bore=0, phase=0, density=1.):
    """Turned axial sections. A nonzero bore returns through the inner wall."""
    c = list(at)
    base = c.pop(axis)
    if bore:
        profile = [*profile,(profile[-1][0],bore),(profile[0][0],bore)]
    verts, faces = [], []
    for u,r in profile:
        for i in range(n):
            t = phase + tau*i/n
            p = [c[0]+r*cos(t), c[1]+r*sin(t)]
            p.insert(axis, base+u)
            verts.append(p)
    for k in range(len(profile) if bore else len(profile)-1):
        for i in range(n):
            a,b = k*n+i, k*n+(i+1)%n
            faces.append((a,b,(b+n)%len(verts),(a+n)%len(verts)))
    if not bore:
        faces.extend([list(range(n)),list(range(len(verts)-n,len(verts)))])
    return solid(verts, faces, mat, density=density)


def pin(x,y,z,r,d,mat,axis=1,n=20,e=.25,bore=0,**kw):
    e = min(e, d*.4, (r-bore)*.45)
    p = [(-d/2,r),(d/2,r)]
    if e:
        p = [(-d/2,r-e),(-d/2+e,r),(d/2-e,r),(d/2,r-e)]
    return lathe((x,y,z),p,mat,axis,n,bore,**kw)


def cut(obj, tool):
    """Subtract a shaped mill from an already turned blank."""
    m = obj.modifiers.new('Pocket', 'BOOLEAN')
    m.operation, m.solver, m.object = 'DIFFERENCE', 'EXACT', tool
    tool.hide_render = True
    entries.pop()


def lip(obj, distance=.5):
    m = obj.modifiers.new('Port radius', 'BEVEL')
    m.width, m.segments, m.angle_limit = .001*distance, 2, .65
    m.harden_normals = True
    obj.modifiers.new('Face normals', 'WEIGHTED_NORMAL').keep_sharp = True


def cable(path, r, mat, n=8, ref=(0,0,1), density=1.):
    verts, faces = [], []
    path = list(map(Vector,path))
    normal = Vector(ref)
    for j,p in enumerate(path):
        direction = (path[min(len(path)-1,j+1)]-path[max(0,j-1)]).normalized()
        v = direction.cross(normal).normalized()
        normal = v.cross(direction).normalized()
        for i in range(n):
            t = tau*i/n
            verts.append(tuple(p + r*(cos(t)*normal + sin(t)*v)))
            if j:
                a,b = (j-1)*n+i, (j-1)*n+(i+1)%n
                faces.append((a,b,b+n,a+n))
    faces.extend([list(range(n)),list(range(len(verts)-n,len(verts)))])
    return solid(verts,faces,mat,smooth=True,density=density)


def screw(x,y,z,r=4,steel='iron'):
    s = 1 if y>0 else -1
    pin(x,y,z,r,.75,'black',n=16,e=0)
    pin(x,y+.42*s,z,r*.78,.85,steel,n=16,e=.28)
    pin(x,y+.87*s,z,r*.44,.2,'rubber',n=6,e=0,phase=x)


def ticks(x,y,z,n=5,step=3.1,h=4,mat='amber'):
    for i in range(n):
        box(x+step*i,y,z,1.35,.55,h if i%3==0 else .7*h,mat,0,density=2)


def dovetail(a,b,z,down=False,w=23,step=12,tuck=0):
    """tuck: how much shorter the web is than the teeth, for a rail that ends on a slope"""
    s = -1 if down else 1
    box((a+b)/2,0,z+s*1.6,b-a-tuck,w-5,4,'black',.7,1)
    # Undercut rail face, with side chamfers on every individual tooth.
    for i in range(int((b-a)/step)):
        x = a+(i+.5)*step
        plate([(y,z+s*h) for y,h in [(-w/2+2,3),(-w/2,5),(-w/2+1.5,7.5),
                                     (w/2-1.5,7.5),(w/2,5),(w/2-2,3)]],
              x,step*.59,'iron',.31,axis=0,seg=1)


def grip(trigger=66, top=17, bottom=-100):
    anchors.update(grip=(0,0,-33), trigger=(trigger,0,top-16))
    # A superelliptical tang that swells into the palm. Bands cut back in layers
    # at their edges. The seams wander, each turn crosses the preceding one.
    def ring(v, phase, extra=0):
        c,s = cos(phase),sin(phase)
        x = 10 + v*.32 + (23.0+1.6*cos((v+58)*.07)+extra)*math.copysign(abs(c)**.63,c)
        y = (15.8+1.5*cos((v+51)*.066)+extra)*math.copysign(abs(s)**.66,s)
        return (x,y,v-.215*(x-10-v*.32))
    def band(rows, mat, k, wrap=False):
        verts, faces = [], []
        n=40
        for j,(z,t) in enumerate(rows):
            for i in range(n):
                a=tau*i/n
                v = z
                if wrap:
                    v += (4.1*cos(k*2.7)+1.4 if len(rows)>8 else -12)*cos(a) + 2.1*sin(2*a+.71*k)+.47*cos(6*a-k)
                    t += .18*sin(9*a+k+j*.8)+.11*cos(13*a+j)
                verts.append(ring(v,a,t))
                if j:
                    p,q = (j-1)*n+i,(j-1)*n+(i+1)%n
                    faces.append((p,q,q+n,p+n))
        faces.extend([list(range(n)), list(range(len(verts)-n,len(verts)))])
        solid(verts,faces,mat,smooth=True,density=1.22)
    band([(v,0) for v in range(bottom-3,26,5)],'rubber',0)
    band([(bottom-5,0),(bottom-4,2.4),(bottom+2,2.6),(bottom+5,.3)],'iron',0)
    for k in range(7):
        a = bottom+6 + k*11.3
        band([(a-2,-.8),(a-.8,1.45),(a,2.35),(a+.9,2.48),(a+2.2,1.94),
              (a+7,2.02),(a+8,1.38),(a+9,1.82),(a+19,1.3),(a+23,-.65)],'tape',k,True)
    # A bias-cut finishing turn cinches the tail under a diagonal fold.
    band([(-66,-1),(-64,2.55),(-63,3.55),(-61,3.25),(-55,2.85),
          (-53,3.1),(-52,3.3),(-51,1.15)],'tape',2,True)
    # Forged guard and a curved trigger on a real cross pin.
    plate([(16,top+6),(trigger+51,top+6),(trigger+45,top-25),
           (trigger+33,top-38),(45,top-38),(28,top-30)],0,19,'iron',1.25,
          [fillet([(38,top),(trigger+37,top),(trigger+35,top-21),
                   (trigger+29,top-31),(48,top-31),(38,top-25)],6)],rounding=3)
    part('trigger',(trigger-2,0,top+2),'Rotate -14 degrees about X to squeeze.')
    pin(trigger-2,0,top+2,4,25,'steel')
    plate([(trigger-8,top+3),(trigger+6,top+3),(trigger+2,top-9),
           (trigger+2,top-16),(trigger+6,top-24),(trigger+9,top-27),
           (trigger+4,top-27),(trigger-3,top-20),(trigger-6,top-10)],0,10,'steel',1,rounding=1.8)
    part()


def safety(x,z,y):
    part('safety',(x,0,z),'Selector detent. Rotate about X.')
    pin(x,0,z,6,2*y,'iron')
    for s in SIDES:
        pin(x,s*y,z,8,3,'black')
        pin(x,s*(y+1),z,6.6,3,'steel')
        plate([(x-24,z-2),(x-22,z+3),(x,z+4),(x+3,z),(x,z-4)],
              s*(y+2),4,'iron',.8)
        screw(x,s*(y+4),z,3.8)
        for k in range(4):
            box(x-20+k*2,s*(y+4),z,1,1.3,4,'steel',.2,1)
    part()


def pad(back, bottom, top, width):
    plate([(back+1,bottom+5),(back+6,(top+bottom)/2),(back,top-5),
           (back+4,top),(back+27,top),(back+27,bottom),(back+5,bottom)],
          0,width,'rubber',3,rounding=4)
    for i in range(int((top-bottom-18)/6)):
        z = bottom+10+6*i
        x = back+6-5*abs(2*(z-bottom)/(top-bottom)-1)
        box(x,0,z,4,width-4,3,'black',.7,1)
    box(back+29,0,(bottom+top)/2,10,width-2,top-bottom-3,'iron',2)
    for s in SIDES:
        for h in (bottom+17,top-17):
            screw(back+29,s*(width/2-1),h,4.3)


def flow(*points):
    """A smooth line through (at, value) points that never overshoots them."""
    x, v = (np.array(k, float) for k in zip(*points))
    s = np.diff(v)/np.diff(x)
    m = np.array([s[0], *[2*a*b/(a+b) if a*b > 0 else 0 for a,b in zip(s,s[1:])], s[-1]])
    def at(u):
        k = int(np.clip(np.searchsorted(x,u)-1,0,len(s)-1))
        h = x[k+1]-x[k]
        t = min(max((u-x[k])/h,0),1)
        return float((1+2*t)*(1-t)**2*v[k] + t*(1-t)**2*h*m[k] + t*t*(3-2*t)*v[k+1] + t*t*(t-1)*h*m[k+1])
    at.ends = points[0][0],points[-1][0]
    return at


def span(a,b,n):
    return [a+(b-a)*i/n for i in range(n+1)]


def loft(rings,mat,r=0,hollow=False,**kw):
    """Skin over equal rings of points, closed by its end faces. A hollow one runs back along its inside."""
    n,m = len(rings[0]),len(rings)
    faces = [(k*n+i, k*n+(i+1)%n, (k+1)%m*n+(i+1)%n, (k+1)%m*n+i)
             for k in range(m if hollow else m-1) for i in range(n)]
    if not hollow:
        faces += [list(range(n)),list(range((m-1)*n,m*n))]
    ob = solid([p for ring in rings for p in ring],faces,mat,r,**kw)
    if not r:
        ob.modifiers.new('Milled flats','WEIGHTED_NORMAL').keep_sharp = True
    return ob


def inset(poly,d):
    """The same outline, clockwise, d further in all round."""
    out = []
    for i,b in enumerate(poly):
        a,b,c = map(Vector,(poly[i-1],b,poly[(i+1)%len(poly)]))
        u,v = (b-a).normalized(),(c-b).normalized()
        n = Vector((u.y+v.y,-u.x-v.x))
        out.append(tuple(b + n*d/(1+u.dot(v))))
    return out


def hull(xs,half,mat,wall=0,lean=None,soft=2.4,r=0,**kw):
    """Loft along the bore. half(x) is the right half of the section there, [(y,z), ...] from the top down;
    wall leaves it hollow, lean(x) rakes a section forward with its height."""
    def ring(x,d=0):
        poly = [*half(x),*[(-y,z) for y,z in half(x)[::-1]]]
        k = lean(x) if lean else 0
        return [(x+k*(z-poly[0][1]),y,z) for y,z in fillet(inset(poly,d) if d else poly,soft,2)]
    rings = [ring(x) for x in xs]
    return loft(rings+[ring(x,wall) for x in xs[::-1]] if wall else rings,mat,r,bool(wall),**kw)


def port(shell,poly,side,floor,c=1.,axis=1):
    """Mill poly into a blank from one side, down to floor on that axis. The mill carries its own chamfer, c wide on
    whatever shape the blank has there: a bevel afterwards shrinks to nothing on the slivers such cuts leave."""
    skin = BVHTree.FromPolygons([v.co for v in shell.data.vertices],[f.vertices for f in shell.data.polygons])
    def at(p,u):
        v = list(p)
        v.insert(axis,u)
        return v
    def depth(p):
        hit = skin.ray_cast(xyz(at(p,400*side))-shell.location,xyz(at((0,0),-side)).normalized())[0]
        return (hit+shell.location)[axis]*1000
    area = sum(a[0]*b[1]-a[1]*b[0] for a,b in zip(poly,poly[1:]+poly[:1]))
    top = list(map(depth,poly))
    rim = list(zip(inset(poly,2*c if area > 0 else -2*c),top))
    cut(shell,loft([[at(p,floor) for p in poly],[at(p,u-side*c) for p,u in zip(poly,top)],
                    [at(p,u+side*c) for p,u in rim],[at(p,side*300) for p,_ in rim]],'black'))


def settle(obj):
    """Make all the cuts, and a hard edge of whatever they left sharper than 37 degrees."""
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    obj.modifiers.clear()
    obj.data = me
    # Where two faces met exactly the cut leaves slivers without an area, which would carry one's shading into the other.
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.dissolve_degenerate(bm,dist=5e-6,edges=bm.edges[:])
    bm.to_mesh(me)
    bm.free()
    me.set_sharp_from_angle(angle=.64)
    obj.modifiers.new('Milled flats','WEIGHTED_NORMAL').keep_sharp = True


def way(shell,r,z,back,front,lean,chamfer=1.4):
    """Bore a receiver from behind, the mouth chamfered along the rake of its back."""
    cut(shell,loft([[(x+lean*k*sin(t),k*cos(t),z+k*sin(t)) for t in span(0,tau,48)[:-1]]
                    for x,k in ((back-30,r+chamfer),(back,r+chamfer),(back+chamfer,r),(front,r))],'black'))


def spar(path,mat,at=0,cut=.5,r=0,soft=2.4,**kw):
    """A sculpted bar, `at` to the right. path: (forward, up, half its breadth, half its depth) along it."""
    rings = []
    for k,(x,z,w,h) in enumerate(path):
        (a,c),(b,d) = path[max(k-1,0)][:2],path[min(k+1,len(path)-1)][:2]
        t = Vector((b-a,d-c)).normalized()
        e = min(w,h)*cut
        p = [(w-e,h),(w,h-e),(w,e-h),(w-e,-h)]
        rings.append([(x-t.y*v,at+y,z+t.x*v) for y,v in fillet([*p,*[(-y,-v) for y,v in p]],soft,2)])
    return loft(rings,mat,r,**kw)


def knurl(at,r,d,n,mat='iron',axis=0,deep=1.,**kw):
    """A gripping ring: teeth all round, r over their tips."""
    c = list(at)
    base = c.pop(axis)
    return plate([(c[0]+k*cos(tau*(i+u)/n),c[1]+k*sin(tau*(i+u)/n)) for i in range(n)
                  for u,k in ((-.36,r-deep),(-.16,r),(.16,r),(.36,r-deep))],base,d,mat,0,axis=axis,**kw)


def lens(x,z,r,bulge):
    """A pane bellied along the bore, towards the front or, less than nothing, the rear."""
    lathe((x,0,z),[(bulge*(1-k*k),r*k) for k in (1,.86,.7,.52,.32,.02)],'glass',n=40)


def socket(shell,x,y,z):
    """A length of rail let into the flat at |y|, on either side, its teeth flush with it. The left one takes the
    laser: anchor_laser lies on the teeth, its -Y out of the side and its -Z down the bore."""
    anchors['laser'] = (x,-y,z)
    for s in SIDES:
        port(shell,fillet(rect(x,z,92,24.5),5),s,s*(y-3.7),.6)
        plate(fillet(rect(x,z,91.4,23.9),4.7),s*(y-4.1),2.6,'black',.4)
        box(x,s*(y-2.6),z,82,1.8,14,'iron',.3,1)
        for i in range(8):
            plate([(s*(y-v),z+h) for v,h in [(2.6,-7),(1.7,-10.4),(.9,-10.4),(0,-8.8),(0,8.8),(.9,10.4),(1.7,10.4),(2.6,7)]],
                  x+(i-3.5)*10,5.4,'iron',.25,axis=0,seg=1)


def butt(back,low,top,width):
    """Rubber pad: back(z) is the line of the shoulder, ribbed across, closed round at heel and toe."""
    rings = []
    n = int((top-low)/3.1)
    for i,z in enumerate(span(low,top,n)):
        end = max(0,1-min(i,n-i)/2.2)**2
        groove = .9 if i%2 and 2<i<n-2 else 0
        w = width(z)*(1-.30*end)
        a,b = back(z)+groove+5*end,back(z)+22-3*end
        p = [(b,w-1.5),(a+7,w-groove),(a+1.6,w-7),(a,max(w-13,2.6))]
        rings.append([(x,y,z) for x,y in fillet([*p,*[(x,-y) for x,y in p[::-1]]],2.4,2)])
    loft(rings,'rubber')


def comb(top,low,w):
    """Cheek rest: a wedge that thins towards the front and is cut there on the same rake as the slots."""
    def half(x):
        t,b,k = top(x),low(x),w(x)
        return [(k*.36,t),(k*.80,t-(t-b)*.14),(k,t-(t-b)*.46),(k*.94,b+(t-b)*.16),(k*.70,b)]
    a,b = top.ends
    lean = flow((a,-.12),(a+30,0),(b-40,.2),(b,.7))
    hull(span(a,b,10),half,'carbon',lean=lean,soft=3.4,r=1.2)


def bolt(heavy, bore):
    x = 12 if heavy else 39
    r = 18 if heavy else 14
    part('bolt',(x,0,bore), 'Lift about -Z, then pull +Z 115 mm.' if heavy else
         'Straight pull along +Z, then drive forward along -Z.')
    lathe((0,0,bore),[(-26,r-4),(-23,r),(-7,r),(-5,r-2),(1,r-2),(3,r),(213 if heavy else 174,r),(216 if heavy else 177,r-2)],
          'steel',n=40)
    for i in range(6):
        # Spiral reliefs on the carrier.
        a = i*tau/6
        path = [(83+t*76,(r-.4)*cos(a+.98*t),(r-.4)*sin(a+.98*t)+bore)
                for t in (0,.125,.25,.375,.5,.625,.75,.875,1)]
        cable(path,1.08,'iron',8,ref=(1,0,0))
    for f in (2,6,171):
        pin(f,0,bore,r+.4,2,'iron',0,32)
    # The left knob lies where the animated thumb closes on it.
    top = bore+(14 if heavy else 7)
    crank = [(x-(8 if heavy else 9),top),(x+8,top),(x+8,bore-16),
             (x-12,bore-46),(x-25,bore-42),(x-8,bore-11)]
    if heavy:
        # A square lug rides in the receiver's slot, the crank clear of its side.
        # The elbow is milled flat where, lifted 58 degrees, it runs under the cover;
        # the flat ends in the lug's side, so no thin edge stands above it.
        box(x,-23.3,bore,16,28.6,12,'iron',1.3)
        arm = plate(crank,-40.3,7.4,'steel',0,rounding=3)
        cut(arm,plate([(-35,bore+7),(-46,bore-8.5),(-60,bore-8.5),(-60,bore+20),
                       (-35,bore+20)],x,60,'black',0,axis=0))
        lip(arm,1.6)
    else:
        pin(x,-22,bore,10,26,'iron',1,24,.9)
        plate(crank,-37,12,'steel',3.4,seg=3,rounding=5)
    q,h = x-16,bore-39
    end = -104 if heavy else -86
    lathe((q,0,h),[(end,10),(end+2,13),(end+23,13),(end+26,10),
                    (end+29,7),(-45,6),(-39,9),(-36.6 if heavy else -30,9)],'iron',1,32)
    pin(q,end,h,8.5,1.6,'black',1,24)
    screw(q,end-.75,h,6)
    for i in range(28):
        t = i*tau/28
        pin(q+13*cos(t),end+12,h+13*sin(t),.67,18,'steel',1,6,0)
    pin(q,end+22,h,13.2,2,'trim',1,28)
    part()


def magazine(heavy):
    x,depth,w = (178,52,124) if heavy else (175,42,103)
    anchors['mag'] = (x,0,8)
    part('mag',(x,0,0),'Withdraw down -Y along the well, reseat +Y.')
    def skew(poly):
        return [(x+u-.08*v,v+.12*u) for u,v in poly]
    def wall(poly,y,d,mat,r,holes=()):
        return plate(skew(poly),y,d,mat,r,[skew(h) for h in holes])
    def deck(low,top,grow,mat,r,a=-1,b=1,bevel=9):
        # A slice of the box between two heights, its upright corners cut off. a, b: which part of its length.
        u,y = w/2+grow,depth/2+1.5+grow
        poly = [(p*u,q) for p,q in [(a,-y),(b,-y),(b,y),(a,y)]]
        if b == 1:
            poly[1:3] = [(u-bevel,-y),(u,bevel-y),(u,y-bevel),(u-bevel,y)]
        if a == -1:
            poly[:1],poly[-1:] = [(-u,bevel-y),(bevel-u,-y)],[(bevel-u,y),(-u,y-bevel)]
        rings = []
        for v in (low,top):
            rings.append([(x+p-.08*v,q,v+.12*p) for p,q in poly])
        return loft(rings,mat,r,seg=1)
    deck(-100,-90,1.4,'iron',1.6)
    deck(-104,-99,.2,'black',.8)
    deck(-1,14,-2,'black',1.25)
    if heavy:
        deck(-92,6,-2.6,'black',1)
        deck(-92,8,-.7,'mid',.9,.66,1,11)
        deck(-92,8,-.7,'mid',.9,-1,-.66,11)
    else:
        deck(-92,8,-.6,'iron',1,.76,1)
        deck(-92,8,-.6,'iron',1,-1,-.76)
        wall(rect(0,-74,w-6,36),0,depth-6,'black',1.4)
        for i in range(4):
            z = -9-i*13.4
            for y in (-7.3,7.3):
                at = (x-.08*z,y,z)
                lathe(at,[(-45,5.7),(-44,6.6),(-42,6.6),(-41,5.5),(-40,6.5),(9,6.3),
                          (15,4.7),(22,4.7)],'brass',n=18)
                lathe(at,[(21,4.5),(31,4.4),(40,2.4),(45,.5)],'copper',n=18)
    for s in SIDES:
        y = depth/2*s
        if heavy:
            wall(rect(0,-42,w*.71,100),y,3,'mid',.68,[slot(u,-46,7,70,.10) for u in (-24,-5,14,33)])
            wall(rect(-51,-42,3.6,58),y+1.4*s,.9,'amber',.3)
        else:
            wall(rect(0,-42,w*.83,100),y,3,'iron',.68,[
                fillet(rect(-13,-28,52,52),5),fillet(rect(29,-28,20,52),4),slot(0,-74,50,5)])
            part('window',(x,0,0),'Smoked inspection pane follows magazine.', 'mag')
            wall(rect(0,-28,w*.80,58),y-2.2*s,.85,'window',.2)
            part('mag')
        for u in (-w*.33,w*.33):
            a,b = skew([(u,-95)])[0]
            screw(a,y+s*2.75,b,3.2)
    part()


def optic(heavy):
    """A turned scope in two slim rings; the M95's carries a thermal on a hinge over its bell."""
    a,rail = (155,113.5) if heavy else (139,99.5)
    anchors['eye'] = (-168 if heavy else -131,0,a)
    t,eye,bell = (17,23.5,31) if heavy else (16,21.5,28.5)
    rear,nose = (-18,262) if heavy else (-24,274)
    # Eyepiece, neck, tube, bell. Both ends are bored out for the glass.
    lathe((0,0,a),[(rear+7,eye-3.6),(rear,eye-3.2),(rear,eye-1.6),(rear+1.6,eye),(rear+20,eye),(rear+22,eye-1.4),
                   (rear+46,eye-2),(rear+60,t),(nose-(76 if heavy else 104),t),(nose-(38 if heavy else 58),bell-1.6),
                   (nose-(32 if heavy else 48),bell),(nose-2,bell),(nose,bell-1.6),(nose,bell-3),(nose-9,bell-3.4)],'black',n=48)
    for u,h in [(3.4,1.6),(8.6,1.6),(13.8,1.6)]:
        pin(rear+u,0,a,eye+.5,h,'rubber',0,40,.3)
    knurl((rear+33,0,a),eye+.4,13,40)
    pin(rear+41.4,0,a,eye-.6,1.6,'trim',0,40,.3)
    box(rear+33,0,a+eye+1.2,10,3.4,3.4,'iron',1)                      # throw lever of the zoom ring
    pin(nose-(29 if heavy else 44),0,a,bell+.35,1.5,'trim',0,48,.3)
    pin(nose-10,0,a,bell+.3,4,'iron',0,48,.3)
    part('eyepiece',(0,0,0),'Ocular lens, a material of its own.' if not heavy else 'Both lenses of the scope, a material of their own.')
    lens(rear+6.5,a,eye-3.2,-3.4)
    if not heavy:
        part('objective',(0,0,0),'Front lens, a material of its own.')
    lens(nose-9.4,a,bell-3.1,4.2)
    part()
    # Saddle and its three drums. The left one is turned by hand, so it stays where thumb and finger close.
    dial = 88 if heavy else 89
    def saddle(x):
        k = (1.07 if heavy else 1)*(.84 if abs(x-dial)>15 else 1)
        return [(q*k,a+v*k) for q,v in [(8,19.5),(15.5,14),(19.5,7),(19.5,-7),(15.5,-14),(8,-19.5)]]
    hull([dial-19,dial-13,dial+13,dial+19],saddle,'black',soft=4)
    def drum(axis,s,r,u,h):
        def at(k):
            return (dial,0,a+k) if axis==2 else (dial,s*k,a)
        pin(*at(u),r+1.8,5,'black',axis,32,1)
        pin(*at(u+3),r+.7,1.4,'trim',axis,32,.3)
        knurl(at(u+3.6+(h-7)/2),r,h-7,30,'iron',axis)
        pin(*at(u+h-2),r-.7,4,'black',axis,32,1.3)
        pin(*at(u+h+.2),r*.42,.7,'steel',axis,6,0)
    drum(2,1,13,t+2.5,14)
    drum(1,1,10.5,t+2.5,15)
    drum(1,-1,10.5,t+2.5,16.5)
    for i in range(5):
        box(dial+(i-2)*4,-13.2-.6*(i%2==0),a+15.4,.9,1.2,3+(i==2)*1.6,'amber' if i==2 else 'trim',0,density=2)
    # One slim cantilever, two rings with their caps screwed down on the tube.
    rings = (48,139) if heavy else (51,137)
    mount = plate([(rings[0]-9,rail-1),(rings[1]+9,rail-1),(rings[1]+9,rail+5),(rings[1]-10,rail+8),(rings[0]+12,rail+8),
                   (rings[0]-9,rail+5)],0,21,'black',1.2,seg=3,rounding=2)
    for s in SIDES:
        for k in (-15,15):
            port(mount,slot((rings[0]+rings[1])/2+k,rail+3.4,24,3.4),s,s*7,.4)
    settle(mount)
    for x in rings:
        arc = [((t+4.4)*cos(q),a+(t+4.4)*sin(q)) for q in span(pi/2,-.72,9)][1:]
        right = [*arc,(9.5,rail+9),(12.5,rail+4),(14.6,rail+3),(14.6,rail-3.6),(11.5,rail-5.4)]
        plate([(-y,z) for y,z in right[::-1]]+[(0,a+t+4.4)]+right,x,13,'mid',1.1,axis=0)
        box(x,0,a,13.4,2*t+9.4,.9,'black',0)
        for s in SIDES:
            box(x,s*(t+4.6),a,10,4.4,9,'mid',1.2)
            for u in (-2.9,2.9):
                pin(x+u,s*(t+5),a+4.6,1.7,1,'steel',2,8,.2)
            pin(x,s*15.2,rail,3.7,3,'steel',1,6,.3)
    if not heavy:
        return
    # Thermal. The hinge crosses the front ring; two arms carry a half shell that lies over the bell, open below,
    # and the sensor stands in front of the glass. Everything under the pin swings forward, so nothing rubs.
    pin(139,0,178,5.4,34,'iron',1,24,.6)
    for s in SIDES:
        plate([(131,168),(147,168),(146,179),(143,184),(135,184),(132,179)],s*14.4,5,'mid',.9)
    part('thermal',(139,0,178),'Hinge around +X to raise the sensor, return to zero to engage.')
    def shell(x,q,lift=0):
        r = bell+5.6
        return [(x,(r-k)*sin(p),a+lift+(r-k)*cos(p)) for k,way in ((0,1),(3.1,-1)) for p in span(-q*way,q*way,18)]
    loft([shell(x,q) for x,q in ((196,.62),(203,.86),(214,1.28),(222,1.50),(268,1.56))],'shell',.8,density=1.5)
    for s in SIDES:
        spar([(139,178,3.4,5.4),(150,178.6,3.4,5),(178,183,3.4,4),(206,189,3.4,3)],'shell',s*8.8)
        pin(139,s*8.8,178,7.4,7,'mid',1,24,.8)
    front = 304
    lathe((0,0,a),[(266,bell-2),(266,bell+3.6),(268,bell+5.6),(290,bell+5.6),(294,bell+3.6),(front-3,bell+2.6),(front,bell+.8),
                   (front,bell-1.6),(front-8,bell-2.6)],'shell',n=48,density=1.5)
    for u in (273,279,285):
        pin(u,0,a,bell+6.1,2.6,'black',0,48,.3)
    pin(front-2.2,0,a,bell-1.4,4,'black',0,48,.4,bell-6)
    pin(front-1.2,0,a,bell-2,3.6,'amber',0,48,.4,bell-5,density=2)
    pin(front-6,0,a,bell+3.5,1.5,'trim',0,48,.3,bell)
    pin(265,0,a,bell-3,3,'black',0,40,.5,bell-8)
    for s in SIDES:
        box(243,s*(bell+5.4),a+9,20,1.8,3,'amber',.4,density=2)
        for x in (226,260):
            screw(x,s*(bell+5.1),a+4,2.7)
    part('objective',(139,0,178),'Front lens, follows the shroud.','thermal')
    lens(front-6,a,bell-4.4,3.4)
    lens(265.6,a,bell-7.6,-1.2)
    part()


def brake(heavy,z):
    end = 916 if heavy else 860
    if heavy:
        # A flattened, eight-sided wedge with three raked chevrons through it.
        w = flow((781,17.5),(794,23),(812,30),(884,33),(916,27))
        blank = hull([781,786,794,803,812,830,860,884,902,912,916],lambda x: [(w(x)*.50,z+w(x)*.80),(w(x),z+w(x)*.34),
                     (w(x),z-w(x)*.34),(w(x)*.50,z-w(x)*.80)],'mid',soft=2.6,r=1.2,seg=3)
        cut(blank,pin(859,0,z,12.5,120,'black',0,32,0))
        for x in (826,853,880):
            for s in SIDES:
                port(blank,fillet([(x-13,z+17),(x-1,z+17),(x+11,z),(x-1,z-17),(x-13,z-17),(x-2,z)],2.5),s,-s,.9)
        settle(blank)
        pin(784,0,z,20.5,9,'iron',0,40,1.4)
        pin(790.5,0,z,21.5,2.4,'trim',0,40,.4)
        pin(end-1.6,0,z,19,3,'iron',0,40,.6,13)
        return
    a = end-84
    pin(a-4,0,z,16.5,20,'tin',0,32,1.4)
    pin(a+4.4,0,z,17.6,2.2,'iron',0,40,.4)
    blank = lathe((a,0,z),[(5,16.4),(12,18.6),(70,19),(80,17.6),(84,15.4)],'tin',0,40,10)
    for i in range(4):
        for s in SIDES:
            port(blank,slot(a+22+i*15.5,z,8,21,.34),s,-s,.8)
    settle(blank)
    pin(end-.8,0,z,12,1.5,'iron',0,32,.2,10)


def peregrine():
    anchors.update(muzzle=(860,0,66),eject=(140,27,66),support=(350,0,13))
    grip(76,18)
    # Skeleton stock: a spar under the bolt's travel and a second that dives to the toe, tied by a raked spine.
    back = flow((-90,-270),(-55,-277),(5,-286),(45,-290),(74,-287))
    butt(back,-90,74,flow((-90,16),(-50,20),(30,21.5),(74,18)))
    spar([(back(z)+25,z,w,7) for z,w in ((-86,14),(-60,17),(0,18),(45,17),(68,14))],'iron')
    z,w,h = flow((-262,50),(-180,46),(-90,36),(-32,33)),flow((-262,15),(-150,11.5),(-32,16)),flow((-262,11),(-150,9),(-32,13.5))
    spar([(x,z(x),w(x),h(x)) for x in span(-262,-32,9)],'carbon')
    z,w,h = flow((-258,-70),(-228,-48),(-190,-21),(-150,-3),(-100,9),(-30,23)),flow((-258,15),(-150,10),(-30,15)),flow((-258,11),(-190,8),(-30,9.5))
    spar([(x,z(x),w(x),h(x)) for x in span(-258,-30,12)],'carbon')
    for s in SIDES:
        for u in (-68,48):
            screw(back(u)+25,s*17.4,u,4)
    comb(flow((-249,90),(-180,89),(-98,78)),flow((-249,65),(-180,60),(-98,56)),flow((-249,17),(-190,20.5),(-98,12.5)))
    for x in (-206,-146):
        pin(x,0,58,4.4,20,'steel',2)
        knurl((x,0,58.6),8.2,4.4,18,'trim',2)
    pin(-26,0,33,13.4,33,'iron',2,32,1.2)
    for h in (21,45):
        pin(-26,0,h,13.9,2.6,'trim',2,32,.5)
    # One milled chassis from the tang to the front of the magazine well, narrower downwards.
    keel = plate([(-20,46),(54,46),(60,50),(294.1,50),(282.2,16),(262,13),(236,9),(197,-1),(160,-11),(119,-21),(112,-17),(110,14),
                  (28,14),(15,0),(-9,0),(-20,17)],0,lambda x,z: 52+.09*(z-46),'carbon',2.2,seg=3,rounding=4)
    for s in SIDES:
        for x in (150,176,202):
            port(keel,slot(x,27,13,21,.5,5),s,s*22.5,.8)
        port(keel,slot(256,31,40,9,.35),s,s*23.5,.7)
    settle(keel)
    for s in SIDES:
        plate([(120,-13),(230,9),(233,4),(120,-20)],s*24.4,2.4,'trim',.5)
        box(178,s*20.5,28,92,3,30,'iron',.5)
        for x,h in [(-4,30),(96,32),(284,34)]:
            screw(x,s*25.6,h,4.2)
    box(134,0,52,130,23,8,'black',1.2)
    # Receiver: a smooth spine over flat walls, raked at the back where the bolt runs out of it.
    wide,high = flow((64,28.2),(80,30),(296,30),(310,28.6)),flow((64,92.8),(80,95.5),(310,95.5))
    def upper(x):
        w,t = wide(x),high(x)
        return [(9,t),(w*.70,t-4.6),(w-1.2,t-15.5),(w,t-20),(w,49),(w-5.5,42)]
    shell = hull([64,80,296,310],upper,'shell',lean=flow((64,.34),(80,.34),(296,.35)),r=1.4,seg=3,density=1.65)
    for s in SIDES:
        port(shell,fillet([(84,55),(182,55),(197,80),(99,80)],6),s,-s,1.2)
    way(shell,15.6,66,64-.34*26.8,300,.34)
    settle(shell)
    box(242,0,66,96,44,30,'mid',2)
    for s in SIDES:
        box(238,s*29.6,52.8,46,1.8,4.6,'black',.5)
        box(233,s*30.1,52.8,32,1.6,2.4,'amber',.3,density=2.)
        ticks(262,s*30.4,52.8,3,3.1,3.4)
        for x,h in [(70,56),(285,55),(291,73.5)]:
            screw(x,s*29.8,h,3.8)
    safety(25,31,26)
    magazine(False)
    bolt(False,66)
    optic(False)
    dovetail(46,158,92,tuck=9)
    # Free-float shroud: round-shouldered, keeled for the hand, running out thin towards the muzzle.
    wide,high,low = (flow((315,28),(338,25.4),(462,23.5),(554,23.5),(600,21)),flow((315,95.2),(462,91.5),(600,86.5)),
                     flow((315,12.5),(420,13),(520,18.5),(600,27)))
    full = flow((315,.80),(470,.83),(600,.93))
    def guard(x):
        w,t,b = wide(x),high(x),low(x)
        return [(9,t),(w*.71,t-5),(w-.9,t-15.5),(w,t-19),(w,46),(w*full(x),b+10),(w*(full(x)-.32),b)]
    hull([308.6,319],lambda x: inset(guard(315),1.3),'trim',lean=lambda x: .35)
    shell = hull([315,322,330,338,360,385,410,436,462,508,554,566,578,590,600],guard,'carbon',3.4,
                 flow((315,.35),(400,.15),(462,0),(554,0),(600,.35)),r=.9,seg=3)
    for i in range(6):
        port(shell,slot(334+i*42,0,28,6.6),1,80,.7,2)
    for s in SIDES:
        for i in range(4):
            port(shell,slot(340+i*31,66,14,27,.5,6),s,s*12,.9)
        port(shell,slot(570,64,8,22,.5),s,s*12,.8)
        for x,w in ((366,64),(436,46)):
            port(shell,slot(x,37.5,w,8),s,s*8,.8)
        path = [(x,s*((wide(x)*.71+9)/2+k*.4),high(x)-2.5+k*.9) for x,k in ((326,3.6),(352,1.9),(462,1.9),(612,1.9))]
        cut(shell,cable(path,3.3,'black',14,ref=(0,0,1)))
    socket(shell,508,23.5,60)
    settle(shell)
    hull([584,589],lambda x: inset(guard(x),3),'black',lean=lambda x: .35)
    part('barrel',(306,0,66),'Recoil along +Z 0–16 mm. Match tube, brake and both damper rods travel together.')
    tube = lathe((0,0,66),[(285,13),(300,15.5),(584,15.5),(598,14.4),(786,14.4)],
                 'tin',n=48,bore=7.1)
    for i in range(8):
        a = tau*i/8
        cut(tube,pin(552,17*cos(a),66+17*sin(a),4.6,395,'iron',0,12,3.6))
    lip(tube,.34)
    for s in SIDES:
        lathe((0,8.8*s,39),[(318,7),(322,7.4),(339,7.4),(341,6),(610,6),
                            (613,7.2),(634,7.2),(638,4.8)],'steel',n=24)
        for x in (345,611,617,630):
            pin(x,8.8*s,39,7.6,1.8,'iron',0,20)
    brake(False,66)
    part()


def harrier():
    z = 67
    anchors.update(muzzle=(916,0,z),eject=(143,34,69),support=(363,0,2))
    grip(70,18)
    # Two buffer tubes side by side under the bolt, so that nothing it carries comes near them.
    back = flow((-82,-312),(-45,-320),(20,-330),(75,-334),(120,-331))
    butt(back,-82,120,flow((-82,17),(-40,22),(60,24),(120,19)))
    spar([(back(h)+26,h,w,8) for h,w in ((-78,15),(-45,19),(20,21),(75,19),(114,15))],'iron')
    for s in SIDES:
        lathe((0,13*s,26),[(-228,9),(-226,11),(-210,11),(-208,9.4),(-206,6.4),(-131,6.4),(-130,9.4),(-128,11),(-62,11),(-60,9.4),(-54,9.4)],
              'mid',n=28)
        pin(-168,13*s,26,6.7,76,'honed',0,24,0)
        for x in (-206.5,-129.5,-66):
            pin(x,13*s,26,11.6,3,'trim',0,28,.5)
        cable([(-203+t*71,13*s+8.6*cos(t*tau*9.25),26+8.6*sin(t*tau*9.25)) for t in span(0,1,148)],1.7,'iron',7,ref=(1,0,0))
    spar([(-212,26,24.5,12.5),(-226,26,24,13.5),(-262,28,20,14),(-304,31,18,14)],'mid')
    x,w,h = flow((-72,-292),(-40,-268),(-8,-244),(20,-226)),flow((-72,14),(-20,11),(20,17)),flow((-72,10),(-20,7),(20,9))
    spar([(x(k),k,w(k),h(k)) for k in span(-72,20,7)],'mid')
    x,w,h = flow((34,-232),(66,-250),(104,-268)),flow((34,16),(66,9.5),(104,14)),flow((34,9),(66,6),(104,8))
    spar([(x(k),k,w(k),h(k)) for k in span(34,104,6)],'mid')
    comb(flow((-303,125),(-235,125),(-160,115)),flow((-303,99),(-235,99),(-160,98)),flow((-303,20),(-240,23),(-160,14)))
    for s in SIDES:
        for h in (-60,31,92):
            screw(back(h)+26,s*(20 if h==31 else 18),h,4.6)
        screw(-250,s*20.6,27,5.6)
    # Receiver: chamfered over the bolt, drawn in towards the back. On the left the handle has its track:
    # up out of the notch, then back along the shoulder, open above, so that nothing lies over the lug.
    wide,high = flow((-68,30.5),(-26,35),(272,35)),flow((-68,102.5),(-26,108),(272,108))
    def upper(x):
        w,t = wide(x),high(x)
        return [(13,t),(w*.79,t-10.5),(w,t-23.5),(w,50),(w-6,42)]
    shell = hull([-68,-26,272],upper,'shell',lean=flow((-68,.2),(-26,.2),(272,.35)),density=1.6)
    cut(shell,plate([(-60,59.5),(-60,130),(-8.6,130),(-8.6,98),(-2,84),(0,75),(0,59.5)],11.5,20,'black',0,axis=0))
    cut(shell,plate([(-14,75),(-19,84),(-60,84),(-60,130),(-8.6,130),(-8.6,98),(-2,84),(0,75)],-35,113,'black',0,axis=0))
    lip(shell,1.3)
    for s in SIDES:
        port(shell,fillet([(106,55),(218,55),(231,78),(119,78)],6),s,-s,1.2)
    way(shell,19.5,z,-68-.2*35.5,235,.2)
    settle(shell)
    # Chassis under it, and behind the trigger a narrower tang where the hands close round it.
    plate([(-60,47.4),(80,47.4),(68,15),(35,15),(23,-6),(-16,1),(-36,20),(-60,20)],0,52,'carbon',2.4,seg=3,rounding=4)
    keel = plate([(50,47.4),(250.8,47.4),(238,12),(228,7),(111,-23),(107,-19),(105,15),(38,15)],
                 0,lambda x,h: 62+.05*(h-49),'carbon',2.4,seg=3,rounding=4)
    for s in SIDES:
        for x in (150,178,206):
            port(keel,slot(x,25,14,23,.5,5),s,s*27.5,.9)
        port(keel,slot(72,31,28,9,.35),s,s*28.5,.8)
    settle(keel)
    box(234,0,67,49,54,42,'black',3)
    for s in SIDES:
        plate([(116,-15),(238,10),(241,4),(116,-22)],s*29.6,2.4,'trim',.55)
        box(178,s*25.5,26,98,3,32,'iron',.5)
        for x,h,y in [(-46,34,25.9),(97,32,30.7),(236,36,30.7)]:
            screw(x,s*y,h,4.7)
        for x,h in [(-20,58),(31,56),(245,57),(252.4,78)]:
            screw(x,s*34.8,h,4.4)
        plate(slot(249,67.6,9,4.6,.35,.8),s*34.9,1.6,'amber',.3,density=2)
        ticks(68,s*35.3,58,5,4.2,4.4)
    safety(12,28,26)
    magazine(True)
    bolt(True,z)
    dovetail(30,162,105,tuck=9)
    optic(True)
    # Six-sided cowl, taking up the receiver's shoulders and drawn in towards the muzzle. Its upper facets are open
    # over the rams.
    mid,drop,side = flow((272,.79),(360,.68)),flow((272,22.5),(360,31),(702,29)),flow((272,49),(360,41),(702,43))
    wide,high,low = flow((272,35),(310,36),(562,36),(702,28.5)),flow((272,107.6),(470,106),(702,96)),flow((272,9),(450,11),(540,15),(702,29))
    def cowl(x):
        w,t,b = wide(x),high(x),low(x)
        return [(13,t),(w*mid(x),t-drop(x)/2),(w,t-drop(x)),(w,side(x)),(w*.48,b)]
    shell = hull([277,286,300,330,370,450,514,562,600,640,672,688,702],cowl,'shell',4,flow((277,.35),(370,0),(640,0),(702,.35)),3.4,1,seg=3,density=1.2)
    for i in range(5):
        port(shell,slot(420+i*52,0,34,7),1,90,.8,2)
    for s in SIDES:
        port(shell,fillet([(376,79),(588,79),(600,high(600)-4.6),(388,high(388)-4.6)],5),s,s*8,1)
        for i in range(4):
            port(shell,slot(604+i*24,57,11,22,.5,5),s,s*10,.9)
        for i in range(8):
            port(shell,slot(470+i*26,(low(470+i*26)+43)/2,12,16,.5,5),s,s*8,.8)
    socket(shell,516,36,57.4)
    settle(shell)
    hull([270.4,282],lambda x: inset(cowl(277),1.6),'trim',lean=lambda x: .35)
    hull([686,692],lambda x: inset(cowl(x),3.6),'black',lean=lambda x: .35)
    # The palm rests on a ribbed swell that carries on the line of the chassis and runs out under the cowl.
    w,low_ = flow((254,29),(290,24),(410,22),(470,15)),flow((254,8),(290,-2),(340,-5.5),(400,-4),(470,11.5))
    spar([(x,(low_(x)+22)/2,w(x)-g,(22-low_(x))/2-g) for i,x in enumerate(span(254,470,54)) for g in [.9*(i%2 and 280<x<440)]],
         'rubber',cut=.6,soft=4)
    for s in SIDES:
        # Oil rams: the housings belong to the cowl, the pistons to the barrel.
        lathe((0,22.5*s,88),[(322,8.5),(327,11.4),(384,11.4),(388,9.6)],'mid',n=28)
        for x in (331,380):
            pin(x,22.5*s,88,12,3.4,'trim',0,28,.6)
    part('barrel',(275,0,z),'Heavy recoil stroke +Z 0–24 mm, return -Z. Both ram shafts move with the brake.')
    lathe((0,0,z),[(243,20),(320,20),(326,18.4),(560,18.4),(700,17.4),(797,17)],'iron',n=44,bore=10)
    for x in (400,428,470,712,722):
        pin(x,0,z,20.4 if x<700 else 19.4,5,'black',0,32,.8,16)
    # The yoke's arms end inside the lock nuts, so that nothing but the rams stands out of the windows.
    arm = [(9,48),(17,58),(20,77),(26,82),(28,88),(25.5,93.5),(19.5,94.5),(13,91),(9,87)]
    plate([*arm,*[(-y,h) for y,h in arm[::-1]]],566,13,'iron',1.3,axis=0,rounding=2)
    for s in SIDES:
        lathe((0,22.5*s,88),[(347,6.6),(390,6.6),(393,8.4),(500,8.4),(504,6.8),(577,6.8),(580,4.6)],'tin',n=24)
        pin(531,22.5*s,88,7,50,'honed',0,24,0)
        for x in (397,496):
            pin(x,22.5*s,88,8.9,3,'iron',0,24,.4)
        pin(566,22.5*s,88,8.9,16,'steel',0,6,.8)
    brake(True,z)
    part()



def reflex(x,z):
    # Recessed emitter behind an open, radiused hood. The window remains
    # completely clear at the eye datum, including the range reticle on TAC-15.
    plate([(-20,z-15),(-20,z+10),(-13,z+17),(13,z+17),(20,z+10),(20,z-15)],
          x,13,'mid',1.25,[fillet(rect(0,z,31,23),4)],axis=0,rounding=3)
    box(x-9,0,z-18,42,38,9,'iron',1.3)
    for s in SIDES:
        plate([(x-37,z-16),(x-36,z-8),(x-15,z-8),(x-7,z+5),(x+6,z+5),(x+7,z-17)],
              s*18,5,'shell',.75,rounding=2)
        for u in (-26,1):
            screw(x+u,20.5*s,z-12,3.8)
        box(x-6,s*17,z+5,1.8,2,4,'amber',.3)
    box(x-23,0,z-12,4,8,2.1,'amber',.4)


def battery():
    # The cell is a hexagonal extrusion along a raked local centreline. Its
    # latch hinges out of the way of the existing rightward ejection stroke.
    c = Vector((-109,0,-8))
    down = Vector((.388,0,-.922)).normalized()
    across = Vector((-down.z,0,down.x))
    def loc(u,v,w):
        return tuple(c + u*across + v*Vector((0,1,0)) + w*down)
    def face(poly,side,d,mat,r,holes=()):
        def project(p):
            return [(loc(u,0,w)[0],loc(u,0,w)[2]) for u,w in p]
        plate(project(poly),side,d,mat,r,[project(h) for h in holes])
    def hexagon(a,b,scale,mat):
        section = [(-23,0),(-16,17),(16,17),(23,0),(16,-17),(-16,-17)]
        solid([loc(u*scale,v*scale,w) for w in (a,b) for u,v in section],
              [list(range(6)),list(range(6,12))]+
              [(j,(j+1)%6,(j+1)%6+6,j+6) for j in range(6)],mat,1.15)
    p = loc(0,0,49)
    part('core',tuple(round(v) for v in p),
         'Once the latch clears, eject laterally +X 34 mm. Reverse from +X 50 mm to insert.')
    hexagon(-6,96,1,'iron')
    hexagon(-7,1,.91,'tin')
    hexagon(92,100,1.10,'black')
    hexagon(98,103,1.13,'mid')
    for s in SIDES:
        face([(-16,13),(-10,16),(-7,24),(-7,64),(-15,71)],17*s,1.3,'black',.5)
        face([(16,20),(9,24),(9,65),(15,75)],17*s,1.3,'mid',.45)
        face(rect(-1.5,31,12,35),s*17.2,1.35,'rubber',.65)
        for i in range(6):
            face(rect(-1.5,20+i*4.2,7,2.4),s*18,1,'amber',.34)
        for u in (-12,12):
            face(rect(u,83,2,7),s*17.6,1,'trim',.27)
        face(rect(0,77,10,5),s*17.6,1,'black',.41)
    part('cell',(-80,23,3),'Heel door. Swing +86 degrees about Y to clear the core.')
    pin(-80,23,3,5,36,'steel',2,20,.5)
    for h in (-12,14):
        pin(-80,23,h,5.6,6,'iron',2,20,.55)
    plate([(-86,20),(-142,20),(-146,8),(-140,-27),(-106,-16),(-82,-8)],
          24,6,'mid',1.2,[fillet([(-132,9),(-103,9),(-103,-7),(-130,-16)],3)],rounding=3)
    screw(-88,27,6,4)
    box(-135,27,13,12,2,3,'amber',.4)
    part()


def fagulha():
    anchors.update(muzzle=(235,0,57),eject=(-109,24,1),eye=(-224,0,120),
                   mag=(-109,0,-8),support=(0,0,-74))
    grip(60,22)
    pad(-225,-11,91,40)
    # Continuous thumbhole arch with heel spar, backed by an open-sided socket.
    plate([(-199,76),(-174,91),(66,91),(83,79),(83,15),(35,15),(23,0),
           (-14,1),(-23,19),(-67,19),(-76,10),(-75,-5),(-47,-76),
           (-22,-89),(-12,-99),(-23,-105),(-58,-89),(-91,-11),
           (-152,-14),(-174,-6),(-199,-6)],0,29,'carbon',2.2,[
               fillet([(-181,2),(-167,25),(-146,25),(-150,0)],3)],rounding=4)
    for s in SIDES:
        plate([(-92,-6),(-81,-5),(-47,-77),(-31,-85),(-39,-95),(-59,-88)],
              s*14,4,'carbon',.95,rounding=3)
        screw(-50,16*s,-84,3.8)
        box(-129,s*15,49,60,6,26,'black',1.25)
        box(21,s*15,54,104,6,36,'black',1.25)
    # Stepped shell, rear inlays and a separate charging skid below the cheekpiece.
    for s in SIDES:
        plate([(-193,91),(-158,91),(-136,69),(-135,36),(-174,-11),
               (-195,-11)],s*18,7,'shell',1.35,
              [fillet([(-188,9),(-179,9),(-167,32),(-188,32)],3)],rounding=3)
        plate([(-173,91),(-90,91),(-105,67),(-116,64),(-158,64)],
              s*19,9,'mid',1.45,rounding=4)
        plate([(-156,66),(-55,66),(-49,62),(-23,62),(-12,39),(-20,33),
               (-145,33),(-155,40)],20*s,6,'shell',1.1,[slot(-119,50,53,18,corner=4)],
              rounding=3,density=1.6)
        box(-116,17.4*s,50,40,2,13,'black',.7)
        box(-107,18.3*s,50,21,2.3,6,'steel',.6)
        for x,h in [(-186,76),(-186,0),(-123,72),(-152,72),(-21,45)]:
            screw(x,s*23,h,3.9)
        pin(-186,s*21.8,59,7.5,3,'black',1,20,.45,5)
        screw(-186,s*21.8,59,4.7)
        ticks(-90,23.2*s,37,5,2.45,3)
        for h in (43,55):
            pin(-95,23*s,h,1.35,1,'cyan',1,12,.1)
        plate([(-16,66),(78,66),(78,21),(62,17),(6,17),(-2,31)],
              s*19,5,'carbon',1.1,[slot(35,52,55,13,corner=4)],rounding=3)
        box(34,17.6*s,52,52,2.2,11,'black',.8)
        for i in range(9):
            box(13+i*4,19*s,52,2,1,8,'cyan' if i<3 else 'iron',.28,1)
        for i in range(3):
            plate([(44+i*5,25),(48+i*5,25),(44+i*5,32),(40+i*5,32)],
                  21.7*s,1.1,'iron',.28)
        plate([(3,20),(26,20),(31,25),(63,25),(69,29),(66,16),(5,16)],
              s*21,4,'iron',.8)
        screw(17,23*s,24,5.5)
        screw(67,23*s,27,5)
        box(9,24*s,24,13,2.4,3.6,'steel',.41)
        ticks(30,22*s,26,3)
        plate([(-72,81),(77,81),(77,61),(55,61),(51,66),(-65,66)],
              s*19,6,'iron',.9,[slot(1+i*23,73,18,7,.35) for i in range(3)],rounding=2)
        screw(66,22*s,72,5.8,'trim')
    plate([(-197,93),(-187,68),(-132,68),(-111,94),(-116,99),(-193,99)],
          0,45,'carbon',1.8,rounding=3)
    plate([(-150,32),(-78,32),(-68,5),(-82,-9),(-137,-28),(-152,-12)],
          -19,6,'mid',1.4,[slot(-132,5,9,21,-.35)],rounding=3)
    for x,h in [(-142,-12),(-81,18)]:
        screw(x,-22,h,4.5)
    for s in SIDES:
        plate([(-147,17),(-135,17),(-130,26),(-110,26),(-113,17),(-140,15)],
              s*23,5,'iron',.7)
        for i in range(6):
            box(-143+2*i,25.5*s,20,1,1,6,'steel',.2,1)
    battery()
    part('shroud',(-36,0,94),'Translate +Z 14 mm to unlock and -Z to close.')
    box(-53,0,94,83,40,10,'blue',2)
    for s in SIDES:
        plate([(-105,77),(-94,92),(-62,106),(-6,106),(-4,101),(-26,77),
               (-49,77),(-53,82),(-74,82),(-78,77)],22.5*s,7,'shell',1,
              [slot(-51+7*i,93,3.6,12,.68) for i in range(5)],rounding=2)
        plate([(-74,98),(-61,105),(-9,105),(-9,102),(-60,102)],s*26,1,'blue',.35)
        for i in range(10):
            box(-73+2*i,21*s,79,1,5,6,'steel',.1,1)
    part()
    dovetail(-5,217,91,step=9)
    reflex(79,120)
    box(150,0,89,150,29,7,'black',1.6)
    box(150,0,24,147,29,6,'black',1.2)
    dovetail(89,220,22,True,step=9)
    for h in (36,78):
        for x in (86,220):
            pin(x,0,h,4.5,51,'steel',1,20,.55)
            box(x,0,h,11,20,19,'iron',1.4)
    pin(85,0,57,9,27,'iron',0,24,.7,4.5)
    pin(96,0,57,8.5,4,'copper',0,24,.35,4.5)
    for s,side in zip(SIDES,'lr'):
        part('rail_'+side,(153,18*s,57),
             f'Transverse pins. Charge to {s*10:+} mm X, vent to {s*12:+} mm, return to zero.')
        for sign in SIDES:
            h = 57+sign*21
            plate([(77,h-12),(107,h-12),(113,h-8),(200,h-8),(206,h-12),(231,h-12),
                   (231,h+12),(207,h+12),(200,h+9),(113,h+9),(107,h+12),(77,h+12)],
                  s*18,14,'shell',1.2,
                  [slot(122+i*23,h,18,5.4) for i in range(4)],rounding=1.8)
            box(155,s*12,h,101,4,13,'black',.8)
            for x in (86,220):
                screw(x,s*25.2,h,4.15)
            for x,b in ((103,-.8),(208,.8)):
                plate(slot(x,h,2,9,b*sign),25*s,1,'iron',.22)
            box(232,s*18,h,6,12,21,'mid',1)
            box(233.2,s*18,h,3.6,13,14,'iron',.54)
            box(214,25.3*s,h,4,1,1.6,'amber',.2)
        # Each pair stays on its own lateral yoke.
        box(79,s*17,57,8,12,35,'mid',1)
    part('fins',(157,0,57),'Lift +Y 3.6 mm to vent. Drive the emissive multiplier with charge.')
    for sign in SIDES:
        h = 57+sign*10
        pin(158,0,h,5.4,138,'black',0,16,.3)
        for i in range(8):
            x = 106+i*14
            pin(x,0,h,6.3,11,'copper',0,14,.35)
            for k in range(4):
                pin(x-4.1+k*2.7,0,h,6.9,1.25,'coil' if k==1 else 'tin',0,14,0)
            for s in SIDES:
                box(x+6.6,5.5*s,h,1.7,2,3,'cyan',.25,1)
        pin(219,0,h,6.8,9,'iron',0,16)
    part()



def drum():
    # The suspension and two axles stay still. The eight-pocket indexing
    # drum, ratchet and witness mark revolve about their common centreline.
    x,z = 190,-16
    anchors['mag'] = (x,0,z)
    for u in (115,265):
        plate([(-22,30),(22,30),(20,-23),(12,-34),(-12,-34),(-20,-23)],
              u,11,'mid',1.8,axis=0,rounding=3)
        pin(u,0,z,12,24,'iron',0,24,1)
        for s in SIDES:
            screw(u,s*20,z,5)
    box(190,0,26,172,40,9,'black',1.6)
    part('drum',(x,0,z),'Index one pocket by rotating +45 degrees about Z. Shaft stays fixed.')
    case = lathe((x,0,z),[(-66,33),(-63,36),(-53,36),(-50,35),(49,35),(52,36),
                          (63,36),(66,33)],'iron',n=48,bore=26)
    for i in range(8):
        t = i*tau/8
        cut(case,pin(x+6,39*cos(t),z+39*sin(t),6.8,76,'iron',0,14,5.1))
        pin(x+63,29*cos(t),z+29*sin(t),4.4,8,'black',0,14,.5)
        pin(x+67,29*cos(t),z+29*sin(t),2.6,2,'brass',0,12,.2)
    lip(case)
    for f in (-1,1):
        pin(x+f*62,0,z,30,9,'mid',0,40,.8,11)
        pin(x+f*52,0,z,36.8,3,'trim',0,40,.4,33)
        pin(x+f*44,0,z,35.6,2,'black',0,40,.3,33)
    pin(145,0,z,39,14,'mid',0,32,.8,32)
    for i in range(16):
        t = tau*i/16
        pin(145,37*cos(t),z+37*sin(t),4,15,'trim' if i%4==0 else 'iron',0,8,.6)
    for s in SIDES:
        box(147,s*40,z,9,2,6,'black',.6)
        box(147,s*41,z,6,1,2.4,'amber',.3)
    part()


def cam(s,side):
    x,y,z = 275,253*s,83
    part('cam_'+side,(x,y,z),
         f'Child of limb_{side}. Spin {138*s:+} degrees about local Y on release. Pivot listed in weapon space.',
         'limb_'+side)
    def circle(r,n=48):
        return [(x+cos(i*tau/n)*r,y+sin(i*tau/n)*r) for i in range(n)]
    holes = [circle(6,18)]
    for j in range(6):
        t = j*tau/6
        holes.append(fillet([(x+r*cos(a+t),y+r*sin(a+t)) for r,a in
            [(12,-.22),(27,-.32),(28,0),(27,.32),(12,.22)]],2,2))
    plate(circle(34),z,8,'shell',.75,holes,axis=2)
    for a in SIDES:
        pin(x,y,z+a*4.5,35,2.2,'iron',2,48,.42,29)
        pin(x,y,z+a*4.5,11,3,'trim',2,28,.32,6)
        for i in range(6):
            t = (i+.5)*tau/6
            pin(x+31*cos(t),y+31*sin(t),z+a*5.6,1.35,.55,
                'amber' if i==0 else 'steel',2,8,0)
    pin(x,y,z,36,3,'black',2,48,.25,33)
    part('string_'+side,(x,y,z),
         'Root-space cam centre to carriage ear. Use ViewmodelRig._pull_string for stretch and aim.')
    end = Vector((36,8.5*s,z))
    start = Vector((x,y,z))
    cable([start,end],1.38,'carbon',12)
    # Pair of serving sleeves binding the string to the two lugs.
    for a,b in ((.09,.15),(.88,.97)):
        cable([start.lerp(end,a),start.lerp(end,b)],1.9,'iron',10)
    part()


def limb(s,side):
    x,y,z = 421,56*s,65
    def horizontal(points,h,d,mat,r=1.1,holes=()):
        def mirror(profile):
            return [(a,s*b) for a,b in profile]
        plate(mirror(points),h,d,mat,r,[mirror(p) for p in holes],axis=2,rounding=3)
    horizontal([(380,15),(440,15),(441,57),(431,67),(401,64),(380,36)],z-17,17,
               'mid',2,[fillet([(394,29),(417,28),(404,47)],3)])
    pin(x,y,z,8,62,'steel',2,24,1)
    part('limb_'+side,(x,y,z),f'Hinge about Y. Release flex {s*5:+} degrees. Fold {-45*s:+} degrees.')
    pin(x,y,z,19,21,'iron',2,32,1,8)
    for h in (56,75):
        pin(x,y,h,19.5,4,'trim',2,32,.4,8)
    horizontal([(404,48),(433,45),(445,54),(444,80),(419,107),(389,91)],
               72,34,'shell',2,[slot(417,85,11,17,-.55)])
    pin(435,76*s,74,6.5,20,'iron',0,24,1)
    pin(445,76*s,74,4.5,2,'steel',0,12,.5)
    pin(446,76*s,74,2.3,1,'black',0,6,0)
    pin(425,80*s,72,8,53,'iron',2,24,.5)
    for h in (47,97):
        pin(425,80*s,h,6,3,'steel',2,16,.5)
        pin(425,80*s,h+(1 if h>72 else -1)*1.6,3,.6,'black',2,6,0)
    # Two laminated leaves on either side of the wheel. The width tapers
    # steadily from the clamped root and opens into a bolted fork at the axle.
    spar = [(399,75),(430,81),(409,121),(381,159),(349,195),(304,237),
            (278,255),(267,245),(293,220),(329,183),(359,145),(383,106)]
    for a in SIDES:
        h = 83+a*14
        horizontal(spar,h,10,'carbon',1.5)
        horizontal([(391,95),(411,105),(403,118),(384,108)],h,12,'iron',.95)
        horizontal([(270,240),(304,213),(320,226),(282,263),(265,262),(262,251)],
                   h,12,'mid',1.25)
        horizontal([(303,215),(310,208),(325,222),(318,230)],h,13,'trim',.8)
        pin(275,253*s,h,10,15,'iron',2,24,.7)
        pin(275,253*s,h+a*8,7.8,4,'steel',2,24,.4)
        pin(275,253*s,h+a*10.15,4,.7,'black',2,6,0)
        pin(x,y,z+a*30,11,5,'mid',2,20,.75)
        pin(x,y,z+a*33,6,2,'steel',2,16,.4)
    pin(275,253*s,83,5.5,41,'steel',2,20)
    cam(s,side)


def arrow():
    z = 83
    part('carriage',(36,0,z),'Slide -Z 245 mm on release and +Z to cock. String ears at X ±8.5 mm.')
    box(36,0,76,23,26,6,'iron',1.4)
    for s in SIDES:
        plate([(23,76),(53,76),(48,88),(40,93),(26,93)],s*10,8,'mid',1,rounding=2)
        pin(36,8.5*s,z,5,11,'steel')
        screw(36,14*s,z,4)
        box(30,16*s,86,8,8,13,'black',1.2)
        ticks(28,20*s,86,2)
    part('bolt_arrow',(40,0,z),'Advance -Z on shot, hide at projectile handoff.')
    pin(249,0,z,4.7,419,'carbon',0,20,.42)
    for x in (47,55,120,437,445):
        pin(x,0,z,5.15,3,'tin' if x in (55,445) else 'steel',0,16,.25)
    for axis in (1,2):
        for s in SIDES:
            points = [(53,4),(64,12),(92,12),(117,4)]
            if axis==1:
                if s<0:
                    continue
                points = [(a,z+b) for a,b in points]
            else:
                points = [(a,b*s) for a,b in points]
            plate(points,0 if axis==1 else z,1.8,'mid',.4,axis=axis,rounding=1.5)
    lathe((0,0,z),[(443,4.6),(447,6),(465,6),(498,1.2),(502,.12)],'honed',n=16)
    for axis in (1,2):
        for s in SIDES:
            def at(p):
                return [(a,b*s+(z if axis==1 else 0)) for a,b in p]
            plate(at([(448,4),(463,14),(499,1),(461,3)]),0 if axis==1 else z,1.95,
                  'steel',.38,[at([(460,6),(464,10),(478,5)])],axis=axis)
    part()


def virote():
    anchors.update(muzzle=(502,0,83),eject=(36,0,83),eye=(-101,0,151),support=(205,0,-46))
    grip(66,18)
    pad(-278,-55,74,40)
    plate([(-249,72),(-209,72),(-199,53),(-232,18),(-232,-23),(-206,-15),
           (-199,-28),(-225,-52),(-249,-52)],0,32,'mid',2,
          [fillet([(-239,40),(-239,58),(-222,58)],3),slot(-227,-37,14,6)],rounding=4)
    pin(-158,0,61,11,118,'carbon',0,24,.9)
    cable([(-216,0,-25),(-89,0,47)],9.8,'carbon',20)
    plate([(-122,48),(-110,74),(-57,74),(-50,28),(-89,26),(-115,10),(-126,27),
           (-104,39)],0,32,'iron',1.9,[slot(-82,51,29,17,.15,4)],rounding=3)
    pin(-46,0,52,16,56,'iron',2,28,.9)
    pin(-46,0,52,17,29,'mid',2,28)
    for s in SIDES:
        for x,h in [(-217,-25),(-218,61),(-243,2),(-101,36)]:
            screw(x,s*16,h,4.2)
    plate([(-43,72),(-22,83),(16,83),(41,58),(112,58),(129,43),(119,14),
           (32,14),(17,-1),(-16,1),(-27,20),(-43,24)],0,41,'iron',2,rounding=4)
    for s in SIDES:
        plate([(-45,76),(16,76),(40,55),(114,55),(125,43),(117,16),(105,15),
               (97,28),(44,28),(35,38),(-38,38),(-45,43)],
              s*22,6,'shell',1.3,[slot(74,46,46,8,.12)],rounding=3,density=1.8)
        for x,h in [(-36,67),(108,46),(110,26)]:
            screw(x,25*s,h,4.5)
        box(68,23*s,46,29,2,4,'amber',.6,density=2)
        pin(14,s*21,28,6.7,3,'mid',1,20,.8)
        box(7,s*22.6,28,20,2.4,4,'iron',.7)
        screw(14,s*23.6,28,4)
        box(75,s*21,22,17,2,4,'black',.6)
        ticks(69,s*22.2,22,5,3.2,3.6)
        pin(95,21*s,21,2.2,1.2,'amber',1,12)
        # Cantilever clears the fletching and the moving latch.
        plate([(-39,75),(-16,103),(3,115),(65,115),(59,102),(11,102),
               (4,80),(-10,74)],s*20,8,'mid',1.35,[slot(28,108,38,6)],rounding=2)
        for x,h in [(-12,89),(54,109)]:
            screw(x,24*s,h,4.5)
    box(62,0,115,148,34,8,'iron',1.4)
    dovetail(-6,136,119)
    box(86,0,128,56,36,7,'black',1.5)
    reflex(97,151)
    # Paired magnetic guide strips along the length of an open titanium lattice.
    cutouts = []
    for j in range(13):
        x = 56+27*j
        direction = 1 if j%2==0 else -1
        cutouts.append(fillet([(x+u,60+v*direction) for u,v in
                         [(-17,7.5),(17,7.5),(5,-7.5),(-5,-7.5)]],2))
    for s in SIDES:
        plate([(13,75),(437,75),(438,58),(421,46),(36,46),(13,58)],
              15.5*s,9,'trim',1.17,cutouts,rounding=2)
        plate([(110,47),(400,47),(381,25),(273,25),(265,16),(114,16)],
              s*15,9,'iron',1.35,
              [slot(161,32,57,9,.4),slot(231,32,58,9,.4),slot(319,36,81,8,.4)],rounding=3)
        box(235,8*s,76,417,8,4,'black',.55)
        box(235,5*s,77,411,3,3,'steel',.44)
        for x in (139,279,373):
            screw(x,19.6*s,41,3.6)
    box(235,0,72,414,26,6,'mid',.75)
    for x in (126,269,399):
        box(x,0,46,12,35,9,'black',1)
    drum()
    arrow()
    for s,side in zip(SIDES,'lr'):
        limb(s,side)


# --- atlas and interchange ---
# Glass is kept out of the atlas material, so that no skin is painted over it.
PANES = {'window':'inspection_glass','eyepiece':'eyepiece_glass','objective':'objective_glass'}


def name_of(key):
    return {'body':'body',**PANES}.get(key,'part_'+key)


def clean_normals(g):
    n,_,area = K.face_normals_centres(g)
    flat = n[g.face_of_corner()]
    bad = np.einsum('ij,ij->i',flat,g.cn) < .02
    g.cn[bad] = flat[bad]
    if K.fix_winding(g):
        raise ValueError(f'{asset} contains reversed faces')
    tri = g.co[g.lv.reshape(-1,3)]
    edge = np.linalg.norm(np.roll(tri,1,axis=1)-tri,axis=-1).max(1)
    keep = area > np.maximum(1e-12,edge*8e-8)
    # Collapse can leave two coincident polygons on a closed island.
    _,unique = np.unique(np.sort(g.lv.reshape(-1,3),axis=1),axis=0,return_index=True)
    mask = np.zeros(g.nfaces,bool)
    mask[unique] = True
    if g.uv is None:
        np.save(work/'hidden.npy',~(keep & mask))
    return g.subset(keep & mask)


def reduce_geo(g,budget):
    # Drop sub-pixel fittings before collapse. Keep at least one solid per
    # moving part, including the very thin strings and selector.
    a = g.co[g.lv]
    lo = np.full((len(g.sources),3),np.inf)
    hi = -lo
    source = g.src[g.face_of_corner()]
    np.minimum.at(lo,source,a)
    np.maximum.at(hi,source,a)
    spans = np.linalg.norm(hi-lo,axis=1)
    keep = spans[g.src] >= .01
    for k in range(len(g.parts)):
        mask = g.part == k
        if not (mask & keep).any():
            keep |= mask & (spans[g.src] == spans[g.src[mask]].max())
    subset = g.subset(keep)
    ratio = min(1.,budget/subset.tri_count())
    meshes,uvs = [],[]
    for k,key in enumerate(g.parts):
        sub = subset.subset(subset.part == k)
        ob = K.to_object(sub,'reduce_'+key,attrs=False)
        mod = ob.modifiers.new('Collapse','DECIMATE')
        mod.use_collapse_triangulate = True
        mod.ratio = min(1.,max(16/sub.tri_count(),ratio))
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        old = ob.data
        ob.modifiers.clear()
        ob.data = me
        bpy.data.meshes.remove(old)
        if 'custom_normal' in me.attributes:
            me.attributes.remove(me.attributes['custom_normal'])
        me.set_sharp_from_angle(angle=.76)
        uv = np.empty(len(me.loops)*2,np.float32)
        me.uv_layers[0].data.foreach_get('uv',uv)
        uvs.append(uv.reshape(-1,2))
        meshes.append((ob,key,1))
    result = K.gather(meshes)
    result.uv = np.concatenate(uvs)
    for ob,_,_ in meshes:
        bpy.data.objects.remove(ob,do_unlink=True)
    return clean_normals(result)


def export(g, suffix=''):
    M = K.weapon_matrix(1,(0,0,0))
    def pivot(p):
        return M[:3,:3] @ np.asarray(xyz(p))
    nodes = []
    for i,key in enumerate(g.parts):
        nodes.append(dict(name=name_of(key),pivot=pivot(parts[key]),geo=g.subset(g.part==i),
                          parent=name_of(parents[key]) if key in parents else None,xform=M,
                          extras={'note':notes[key]} if key in notes else None))
    for k,p in anchors.items():
        # what is hung in the laser's socket lies on its side there: -Y to the left, still -Z down the bore
        nodes.append(dict(name='anchor_'+k,pivot=pivot(p),turn=(0,pi/2,0) if k == 'laser' else None))
    K.export_glb(str(work/('geom'+suffix+'.glb')),nodes)


def bake(g):
    work.mkdir(parents=True,exist_ok=True)
    size = 2048
    for ob,_,_ in entries:
        ob.hide_render = True
    # Never discard occluded faces on the rest assembly. All moving groups
    # must look complete when stripped, even with the bolt and magazine out.
    vis = clean_normals(g)
    atlas = K.unwrap(vis,size,margin_px=3,shape='CONVEX')
    np.save(work/'uv.npy',vis.uv)
    export(vis)
    export(reduce_geo(vis,13960),'_lod')
    obj = K.to_object(vis,'atlas')
    bpy.context.view_layer.update()
    err = K.check_normals(obj,vis)
    if err >= .002:
        raise ValueError(f'{asset} corner normals drifted during atlas conversion ({err})')
    lo,hi = vis.co.min(0),vis.co.max(0)
    scene.world.light_settings.distance = .035
    bk = K.Baker(size,1)
    def save(name,data,fmt=np.float16):
        K.save_npy(str(work/(name+'.npy')),data.astype(fmt))
    # A single indexed material bake makes the three coatings register exactly.
    for i,mat in enumerate(obj.data.materials):
        b = K._principled(mat)
        b.inputs['Emission Color'].default_value = ((i+1)/32,0,0,1)
        b.inputs['Emission Strength'].default_value = 1.
        b.inputs['Alpha'].default_value = 1.
    px = bk.run([obj],'EMIT')
    save('cover',px[...,3]>.5,bool)
    save('id',np.rint(px[...,0]*32),np.uint8)
    save('normal',bk.run([obj],'NORMAL',normal_space='TANGENT')[...,:3])
    # Each moving assembly is baked without the shadows of neighbours that
    # would otherwise remain printed on its face after it moves.
    obj.hide_render = True
    split = vis.subset(np.ones(vis.nfaces,bool))
    for i,key in enumerate(vis.parts):
        idx = np.unique(split.lv[np.repeat(split.part==i,split.lt)])
        split.co[idx,1] += i
    exploded = K.to_object(split,'occlusion')
    bpy.context.view_layer.update()
    save('ao',bk.run([exploded],'AO',samples=16)[...,0])
    exploded.hide_render = True
    obj.hide_render = False
    mat = bpy.data.materials.new('probes')
    mat.use_nodes = True
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    obj.data.polygons.foreach_set('material_index',np.zeros(vis.nfaces,np.int32))
    nt = mat.node_tree
    nt.nodes.clear()
    node,link = nt.nodes.new,nt.links.new
    geom = node('ShaderNodeNewGeometry')
    emit = node('ShaderNodeEmission')
    link(emit.outputs[0],node('ShaderNodeOutputMaterial').inputs[0])
    def probe(name,socket,samples=1,fmt=np.float16):
        link(socket,emit.inputs[0])
        save(name,bk.run([obj],'EMIT',samples=samples)[...,:3],fmt)
    def mapped(src,gain,offset):
        ma = node('ShaderNodeVectorMath')
        ma.operation = 'MULTIPLY_ADD'
        link(src,ma.inputs[0])
        ma.inputs[1].default_value = gain
        ma.inputs[2].default_value = offset
        return ma.outputs[0]
    pos = geom.outputs['Position']
    normal = geom.outputs['Normal']
    probe('wear3',mapped(pos,1/(hi-lo),-lo/(hi-lo)),fmt=np.float32)
    probe('wear2',mapped(normal,(.5,)*3,(.5,)*3))
    bevel = node('ShaderNodeBevel')
    bevel.samples = 8
    bevel.inputs['Radius'].default_value = .0023
    dot = node('ShaderNodeVectorMath')
    dot.operation = 'DOT_PRODUCT'
    link(bevel.outputs[0],dot.inputs[0])
    link(normal,dot.inputs[1])
    gain = node('ShaderNodeMath')
    gain.operation = 'MULTIPLY_ADD'
    gain.inputs[1].default_value = -6
    gain.inputs[2].default_value = 6
    link(dot.outputs['Value'],gain.inputs[0])
    rgb = node('ShaderNodeCombineColor')
    link(gain.outputs[0],rgb.inputs[0])
    for i,scale in enumerate([(41,41,41),(49,1080,1080)]):
        noise = node('ShaderNodeTexNoise')
        noise.inputs['Scale'].default_value = 1.
        noise.inputs['Detail'].default_value = 5.-i*2
        link(mapped(pos,scale,(0,0,0)),noise.inputs[0])
        link(noise.outputs['Fac'],rgb.inputs[i+1])
    probe('wear1',rgb.outputs[0],3)
    bk.free()
    def godot(p):
        return [round(u*.001,6) for u in (p[1],p[2],-p[0])]
    meta = dict(id=asset,source='weapons_v3.py',bake_size=size,materials=vis.materials,
                triangles_source=g.tri_count(),checks={'max_normal_error':err},
                anchors={k:godot(v) for k,v in anchors.items()},atlas=atlas,
                parts={name_of(k):dict(pivot=godot(parts[k]),note=notes[k],
                       **({'parent':name_of(parents[k])} if k in parents else {}))
                       for k in parts if k != 'body' and k not in PANES},
                wear=dict(lo=lo.tolist(),hi=hi.tolist(),
                          spots=[list(xyz(anchors[k])) for k in ('mag','eject','trigger')]))
    (work/'meta.json').write_text(json.dumps(meta,indent=1))
    write_far(meta)


def write_far(meta):
    from weapons_v3_far import build

    # A standalone pass can rebuild the distance meshes from the same
    # published pivots without re-opening the original Cycles bake.
    def datum(v):
        return (-1000*v[2],1000*v[0],1000*v[1])
    anchors.update({k:datum(v) for k,v in meta['anchors'].items()})
    for key,v in meta['parts'].items():
        part(key.removeprefix('part_'),datum(v['pivot']),v['note'],
             v.get('parent','').removeprefix('part_') or None)
    if asset == 'peregrine':
        part('window',parts['mag'],'Smoked inspection pane follows magazine.', 'mag')
        part('eyepiece',(0,0,0),'Ocular lens, a material of its own.')
        part('objective',(0,0,0),'Front lens, a material of its own.')
    if asset == 'harrier':
        part('eyepiece',(0,0,0),'Both lenses of the scope, a material of their own.')
        part('objective',parts['thermal'],'Front lens, follows the shroud.','thermal')
    first = len(entries)
    build(asset, part, plate, box, pin, cable, rect, loft)
    g = gather(entries[first:])
    assert set(parts) == set(g.parts)

    # Project each face onto the appropriate padded material patch. These
    # UVs keep even the one-pixel bars solid when viewed at long range.
    slots = list(palette('carbon'))
    tiles = np.array([slots.index(k) for k in g.materials])[g.mat]
    n,_,_ = K.face_normals_centres(g)
    axis = np.argmax(abs(n),axis=1)
    xy = np.stack([(axis+1)%3,(axis+2)%3],axis=1)
    coords = np.take_along_axis(g.co[g.lv].reshape(-1,3,3),xy[:,None,:],axis=2)
    uv = (coords-coords.min(1,keepdims=True))/np.maximum(np.ptp(coords,axis=1,keepdims=True),1e-8)
    origin = np.stack([tiles%5,tiles//5],axis=1)
    g.uv = ((origin[:,None,:] + .24 + uv*.52)/[5,4]).reshape(-1,2)
    g.uv[:,1] = 1-g.uv[:,1]
    work.mkdir(parents=True,exist_ok=True)
    export(clean_normals(g),'_far')


# --- studio ---
def studio(view, target, res, focus=None, samples=8):
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.resolution_percentage = 100
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.cycles.use_adaptive_sampling = False
    scene.world.use_nodes = True
    scene.world.node_tree.nodes.get('Background').inputs[0].default_value = (.19,.21,.25,1)
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    bpy.context.view_layer.update()
    v = Vector(view).normalized()
    q = (-v).to_track_quat('-Z','Y')
    objs = [o for o in scene.objects if o.type=='MESH' and not o.hide_render]
    points = np.array([q.inverted() @ (o.matrix_world @ w.co) for o in objs for w in o.data.vertices])
    lo,hi = points.min(0),points.max(0)
    center = q @ Vector((lo+hi)*.5)
    width = max((hi-lo)[0],(hi-lo)[1]*res[0]/res[1])*1.04
    scale = float(width)
    if focus:
        x,y,z,width = focus
        center = Vector((y,x,z))*.001
    if not scene.camera:
        bpy.ops.object.camera_add()
        scene.camera = bpy.context.object
    cam = scene.camera
    cam.location = center+v*1.9
    cam.rotation_euler = q.to_euler()
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = width
    cam.data.clip_start = .001
    for ob in list(scene.objects):
        if ob.type == 'LIGHT':
            bpy.data.objects.remove(ob,do_unlink=True)
    def light(x,y,z,w,h,power,color):
        bpy.ops.object.light_add(type='AREA',location=center+q @ Vector((x,y,z))*scale)
        ob = bpy.context.object
        ob.rotation_euler = (center-ob.location).to_track_quat('-Z','Y').to_euler()
        ob.data.shape = 'RECTANGLE'
        ob.data.size,ob.data.size_y = w*scale,h*scale
        ob.data.energy = power*scale**2
        ob.data.color = color
    light(-.22,.64,.54,1.65,.3,15,(1,.92,.82))
    light(.45,-.66,.86,1.2,.26,7,(.67,.82,1))
    light(.05,.46,-.44,1.7,.28,20,(.63,.8,1))
    light(.7,.19,.68,.32,1,7,(1,.85,.67))
    light(-.62,.09,.78,.28,1.25,4,(.77,.83,1))
    scene.render.resolution_x,scene.render.resolution_y = res
    scene.render.filepath = str(pictures/target)
    bpy.ops.render.render(write_still=True)


def render():
    focus = {
        'peregrine':(225,-10,92,.50), 'harrier':(172,-10,112,.54),
        'fagulha':(150,0,66,.228), 'virote':(324,-139,79,.49)
    }[asset]
    for finish in ['carbon','gilt','ember']:
        for obj in list(scene.objects):
            if obj.type=='MESH' or obj.type=='EMPTY':
                bpy.data.objects.remove(obj,do_unlink=True)
        bpy.ops.import_scene.gltf(filepath=str(out/(asset+'_'+finish+'.glb')))
        if finish=='carbon':
            studio((1,.055,.09),asset+'_right.png',(1920,780),samples=9)
            studio((-1,-.04,.075),asset+'_left.png',(1920,780),samples=9)
            studio((.71,.56,.77) if asset=='virote' else (.78,.74,.38),asset+'_three_quarter.png',(1920,980),samples=11)
            studio((-.8,.57,.87) if asset=='virote' else (-.88,.48,.30),asset+'_detail.png',(1560,960),focus,samples=12)
        else:
            studio((1,.17,.22),asset+'_'+finish+'.png',(1280,540),samples=7)


def gather(objects):
    bpy.context.view_layer.update()
    for ob,_,_ in objects:
        tri = ob.modifiers.new('Consistent tessellation','TRIANGULATE')
        tri.keep_custom_normals = True
    return K.gather(objects)


if mode == 'render':
    render()
elif mode == 'far':
    write_far(json.loads((out/(asset+'_carbon.json')).read_text()))
else:
    builders = {'peregrine': peregrine, 'harrier': harrier, 'fagulha': fagulha, 'virote': virote}
    builders[asset]()
    g = gather(entries)
    if mode == 'preview':
        studio((-.13,1,.13),asset+'_preview.png',(1540,620),samples=4)
    else:
        bake(g)
