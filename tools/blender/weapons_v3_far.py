"""Distance silhouettes for the kinetic prototypes, in the hero's millimetre frame.

Every long span and every moving part has its own solid. Keeping the outside
profiles explicit prevents the triangle budget being spent on tiny fasteners,
the spring windings, or the overlapping turns of the tape.
"""
from math import cos, sin, tau


def build(asset, part, plate, box, pin, cable, rect, loft):
    sides = (-1, 1)

    def panel(points, width, material, y=0, holes=(), axis=1):
        plate(points, y, width, material, 0, holes, axis=axis)

    def block(x, z, length, width, height, material, y=0):
        box(x, y, z, length, width, height, material, 0)

    def rod(x, z, radius, length, material, y=0, axis=0, n=8):
        pin(x, y, z, radius, length, material, axis, n, 0)

    def sight(x, z):
        block(x-9, z-18, 42, 38, 9, 'iron')
        panel(rect(0,z,40,32), 14, 'mid', x, [rect(0,z,30,22)], 0)

    def grip(x):
        part()
        panel([(-10,19),(37,19),(3,-96),(-44,-96)], 35, 'tape')
        block(-21,-98,49,36,9,'iron')
        panel([(16,23),(x+50,23),(x+43,-10),(x+33,-20),(35,-20)],
              18,'iron',holes=[rect((x+74)/2,2,x-4,29)])
        part('trigger')
        panel([(x-7,22),(x+4,22),(x-1,2),(x+7,-7),(x-4,-4)], 10, 'steel')
        part()

    def prism(stations, material, rake=0):
        """Straight-sided loft along the bore: (forward, right half of the section from the top down)."""
        rings = []
        for u,half in stations:
            top = half[0][1]
            k = rake if u in (stations[0][0],stations[-1][0]) else 0
            rings.append([(u+k*(v-top),y,v) for y,v in [*half,*[(-y,v) for y,v in half[::-1]]]])
        loft(rings,material)

    def turned(z, profile, material, n=10):
        loft([[(u,r*cos(tau*i/n),z+r*sin(tau*i/n)) for i in range(n)] for u,r in profile],material)

    def bow(points, width, material):
        """A bent bar of the stock: (forward, up, half its depth) along it."""
        up = [(u,v+h) for u,v,h in points]
        panel(up+[(u,v-h) for u,v,h in points[::-1]],width,material)

    def scope(heavy):
        a, rail = (155,113) if heavy else (139,99)
        t, eye, bell = (17,23.5,31) if heavy else (16,21.5,28.5)
        rear, nose = (-18,262) if heavy else (-24,274)
        d = 88 if heavy else 89
        turned(a,[(rear,eye-1),(rear+22,eye),(rear+46,eye-2),(rear+60,t),(nose-(76 if heavy else 104),t),
                  (nose-(36 if heavy else 54),bell),(nose,bell)],'black')
        rod(rear+33,a,eye+1.2,12,'iron',n=10)
        block(d,a,30,37,35,'black')
        rod(d,a,10.5,72,'iron',axis=1,n=6)
        rod(d,a+t+9,13,17,'iron',axis=2)
        for u in ((48,139) if heavy else (51,137)):
            panel([(-11,rail-3),(11,rail-3),(t+4,a-2),(t+3,a+10),(8,a+t+4),(-8,a+t+4),(-t-3,a+10),(-t-4,a-2)],
                  13,'mid',u,axis=0)
        block(94,rail+3,104,21,9,'black')
        part('eyepiece')
        rod(rear,a,eye-3,3,'glass')
        if heavy:
            rod(nose,a,bell-3,3,'glass')
        part('objective')
        if heavy:
            rod(303,a,bell-5,3,'glass')
        else:
            rod(nose,a,bell-3,3,'glass')
        part()

    def rifle(heavy):
        z = 67 if heavy else 66
        x = 12 if heavy else 39
        slot = lambda u,v,l,h: [(u-l/2-h/4,v-h/2),(u+l/2-h/4,v-h/2),(u+l/2+h/4,v+h/2),(u-l/2+h/4,v+h/2)]
        grip(70 if heavy else 76)
        part('bolt')
        rod(101,z,18 if heavy else 14,222,'steel')
        rod(x,z,10,36,'iron',-22,1,6)
        panel([(x-10,z+9),(x+9,z+8),(x+7,z-17),(x-17,z-46),(x-25,z-37)],12,'steel',-37)
        rod(x-16,z-39,12,68 if heavy else 52,'iron',-68 if heavy else -61,1)
        part('safety')
        rod(12 if heavy else 25,29 if heavy else 31,8,64 if heavy else 60,'iron',axis=1,n=6)
        part('mag')
        w = 124 if heavy else 103
        d = 52 if heavy else 42
        def skew(a,h,l,t):
            return [(178+u-.08*v,v+.12*u) for u,v in rect(a,h,l,t)]
        panel(skew(0,-42,w,101),d-10,'mid' if heavy else 'iron')
        panel(skew(0,-42,w-16,101),d+2,'mid' if heavy else 'iron')
        panel(skew(0,-97,w+3,12),d+4,'black')
        if heavy:
            panel(skew(-51,-46,4,57),d+3,'amber')
            for u in (-24,-5,14,33):
                panel(skew(u,-46,7,70),d+3,'black')
        else:
            for v in (-15,-28,-41):
                panel(skew(-2,v,72,9),d+3,'brass')
            panel(skew(16,-28,6,52),d+3.6,'iron')
        if not heavy:
            part('window')
            for s in sides:
                panel(skew(0,-28,80,54),1,'window',s*22.6)
        part()
        scope(heavy)
        if heavy:
            block(96,109,132,23,8,'iron')
            # Receiver: the track of the bolt handle lies open on its left shoulder.
            whole = [(13,108),(28,97),(35,84),(35,50),(29,42)]
            prism([(22,whole),(272,whole)],'shell',.35)
            panel([(-10,42),(29,42),(35,50),(35,84),(28,97),(13,107),(-10,107)],90,'shell',-23,axis=0)
            panel([(-68,42),(2,42),(2,84),(-60,82)],10,'shell',-29)
            rod(-26,z,19,66,'black',n=6)
            panel(slot(170,68,112,24),71,'black')
            panel(slot(164,69,88,15),72,'steel')
            panel(slot(249,67,9,5),71.5,'amber')
            panel([(-60,47),(251,47),(238,12),(228,7),(111,-23),(105,15),(35,15),(23,-6),(-16,1),(-36,20),(-60,20)],61,'carbon')
            # Cowl, the windows over its rams, the rams.
            cowl = lambda w,t,d,e,b: [(13,t),(w,t-d),(w,e),(w*.48,b)]
            prism([(277,cowl(35.7,107.5,24,48,9)),(360,cowl(36,107,31,41,9)),(540,cowl(36,103.6,31,41,15)),
                   (702,cowl(28.5,96,29,43,29))],'shell',.35)
            for s in sides:
                loft([[(u+.5*(v-90),s*(q+k),v) for q,v,k in ((t0,t-4,1),(t0+15.5,t-25,1),(t0+15.5,t-25,-9),(t0,t-4,-9))]
                      for u,t,t0 in ((386,107,16),(592,102,15.4))],'black')
                rod(355,88,11.5,64,'mid',s*22.5,n=6)
            panel(slot(516,57.4,80,20),73,'black')
            for u,w in ((604,69),(628,66),(652,62.6)):
                panel(slot(u,57,11,20),w,'black')
            for u,w in ((490,60),(536,59),(582,57),(628,51)):
                panel(slot(u,31,16,15),w,'black')
            block(360,5,180,43,24,'rubber')
            for s in sides:
                rod(-94,26,11,70,'mid',s*13,n=6)
            block(-168,26,84,42,14,'steel')
            panel([(-204,39),(-204,13),(-304,16),(-304,45)],45,'mid')
            bow([(-300,-66,9),(-262,-30,9),(-222,20,8)],26,'mid')
            bow([(-272,106,8),(-250,66,7),(-228,34,8)],22,'mid')
            panel([(-303,125),(-235,125),(-160,115),(-172,98),(-303,99)],42,'carbon')
            panel([(-331,120),(-303,120),(-288,-78),(-312,-82),(-330,20),(-334,75)],44,'rubber')
            part('barrel')
            rod(540,z,18,490,'iron')
            for s in sides:
                rod(446,88,8.5,120,'tin',s*22.5,n=6)
                rod(543,88,7,74,'steel',s*22.5,n=6)
            block(566,87,13,62,16,'iron')
            wedge = lambda w: [(w*.5,z+w*.8),(w,z+w*.34),(w,z-w*.34),(w*.5,z-w*.8)]
            prism([(782,wedge(19)),(812,wedge(30)),(884,wedge(33)),(916,wedge(27))],'mid')
            for u,w in ((826,64),(853,66.4),(880,67.4)):
                panel([(u-13,z+15),(u-1,z+15),(u+11,z),(u-1,z-15),(u-13,z-15),(u-2,z)],w,'black')
            rod(915.4,z,12.5,2,'black',n=6)
            part('thermal')
            turned(155,[(266,34),(272,36.6),(292,36.6),(304,32)],'shell')
            rod(303,155,29.6,2.4,'amber',n=10)
            arch = lambda u,q,r: [(u,r*sin(p),155+r*cos(p)) for p in [q*(i/3-1) for i in range(7)]]
            loft([arch(u,q,36.6)+arch(u,q,32.6)[::-1] for u,q in ((198,.62),(222,1.45),(268,1.55))],'shell')
            for s in sides:
                panel([(134,184),(146,184),(210,192),(210,186),(146,172),(134,172)],7,'shell',s*8.8)
            panel(slot(243,164,20,4),73.4,'amber')
        else:
            block(102,96,112,23,8,'iron')
            whole = [(9,95),(21,91),(29.6,78),(30,50),(25,42)]
            prism([(62,[(8,92),(20,87),(27.5,75),(28,49),(23,42)]),(82,whole),(310,whole)],'shell',.35)
            panel(slot(140,68,98,24),61,'black')
            panel(slot(136,68,80,15),62,'steel')
            block(236,53,40,61,3,'amber')
            panel([(-20,46),(293,46),(282,16),(262,13),(236,9),(119,-21),(110,-17),(110,14),(28,14),(15,0),(-9,0),(-20,17)],51,'carbon')
            rod(-26,33,13.5,33,'iron',axis=2)
            shroud = lambda w,t,b,f: [(9,t),(w*.72,t-5),(w,t-18),(w,46),(w*f,b+10),(w*f-9,b)]
            prism([(312,shroud(28,95,12.5,.8)),(345,shroud(25.2,94,12.6,.8)),(430,shroud(23.6,92,13.3,.82)),
                   (520,shroud(23.5,90,18.5,.86)),(600,shroud(21,86.5,27,.93))],'carbon',.35)
            for u,w in ((340,51.6),(371,50.4),(402,49.4),(433,48.6)):
                panel(slot(u,66,13,24),w,'tin')
            block(508,60,82,48,20,'black')
            block(400,37.5,110,47,6,'steel')
            for u in range(348,560,68):
                block(u,91.4,30,6,3.4,'black')
            bow([(-262,50,11),(-180,46,9),(-90,36,10),(-30,33,13)],27,'carbon')
            bow([(-258,-70,11),(-228,-48,9),(-190,-21,8),(-150,-3,8),(-100,9,8),(-30,23,9)],25,'carbon')
            panel([(-249,90),(-180,89),(-98,78),(-113,56),(-180,60),(-249,65)],37,'carbon')
            panel([(-287,74),(-258,74),(-240,-86),(-268,-90),(-285,0),(-290,45)],41,'rubber')
            for u in (-206,-146):
                rod(u,57,6,16,'steel',axis=2,n=6)
            part('barrel')
            turned(z,[(300,15.5),(584,15.5),(776,14.4)],'tin',12)
            for s in sides:
                rod(480,39,6.2,300,'steel',s*8.8,n=6)
                rod(626,39,7.4,22,'steel',s*8.8,n=8)
            turned(z,[(768,16.5),(788,18.6),(846,19),(860,15.6)],'tin',12)
            for u in (798,813.5,829,844.5):
                panel(slot(u,z,7,19),38.6,'black')
            rod(859.6,z,10.5,1.6,'black')
        part()

    def rail():
        grip(60)
        block(-208,40,34,40,102,'rubber')
        panel([(-196,89),(80,89),(80,16),(35,15),(20,0),(-15,0),(-24,18),
               (-68,18),(-76,-5),(-47,-76),(-19,-91),(-24,-105),(-58,-89),
               (-91,-11),(-152,-14),(-176,-6),(-196,-6)],33,'carbon')
        panel([(-197,93),(-187,68),(-132,68),(-111,99),(-193,99)],45,'carbon')
        for s in sides:
            panel([(-193,91),(-158,91),(-136,69),(-135,36),(-174,-11),(-195,-11)],
                  7,'shell',18*s,[[(-188,9),(-179,9),(-167,32),(-188,32)]])
            panel([(-156,66),(-55,66),(-23,62),(-12,39),(-20,33),(-145,33)],
                  7,'shell',20*s,[rect(-119,50,53,18)])
            block(-107,50,21,5,6,'steel',17*s)
            block(-85,38,22,2,4,'amber',23*s)
            block(32,51,59,3,14,'black',17*s)
            block(16,51,13,2,8,'cyan',19*s)
            panel([(-16,66),(78,66),(78,21),(62,17),(6,17),(-2,31)],5,'carbon',19*s,
                  [rect(35,52,55,13)])
            panel([(-72,81),(77,81),(77,61),(55,61),(51,66),(-65,66)],
                  6,'iron',19*s,[rect(1+i*23,73,18,7) for i in range(2)])
            rod(-186,59,7.5,4,'iron',21*s,1,6)
        part('core')
        panel([(-131,0),(-88,-16),(-51,-104),(-94,-114)],34,'iron')
        panel([(-95,-104),(-52,-91),(-48,-104),(-94,-114)],38,'mid')
        for s in sides:
            for i in range(4):
                block(-101+2.5*i,-27-6*i,9,2,3,'amber',s*17)
        part('cell')
        panel([(-86,20),(-142,20),(-146,8),(-140,-27),(-106,-16),(-82,-8)],6,'mid',24,
              [[(-132,9),(-103,9),(-103,-7),(-130,-16)]])
        rod(-80,3,5,36,'steel',23,2,6)
        part('shroud')
        block(-53,94,83,40,10,'blue')
        for s in sides:
            panel([(-105,77),(-94,92),(-62,106),(-6,106),(-26,77)],
                  7,'shell',22.5*s,[rect(-51+8*i,93,4,12) for i in range(3)])
        part()
        block(108,93,223,24,12,'iron')
        block(150,24,147,29,10,'black')
        sight(79,120)
        for h in (36,78):
            for x in (86,220):
                rod(x,h,4.5,53,'steel',axis=1,n=5)
        for s,side in zip(sides,'lr'):
            part('rail_'+side)
            for h in (36,78):
                panel(rect(154,h,154,23),14,'shell',18*s,[rect(155,h,95,6)])
                block(155,h,101,4,13,'black',s*12)
                block(232,h,6,12,21,'mid',s*18)
            block(79,57,8,12,35,'mid',s*17)
        part('fins')
        for h in (47,67):
            rod(158,h,6,138,'copper',n=6)
            for x in range(106,211,21):
                rod(x,h,7,5,'coil',n=4)
        part()

    def crossbow():
        grip(66)
        block(-262,10,32,40,129,'rubber')
        panel([(-249,72),(-209,72),(-199,53),(-232,18),(-232,-23),(-206,-15),
               (-199,-28),(-225,-52),(-249,-52)],32,'mid')
        rod(-158,61,11,118,'carbon')
        cable([(-216,0,-25),(-89,0,47)],10,'carbon',6)
        panel([(-122,48),(-110,74),(-57,74),(-50,28),(-89,26),(-115,10),(-126,27),
               (-104,39)],32,'iron',holes=[rect(-82,51,29,17)])
        rod(-46,52,17,56,'mid',axis=2)
        panel([(-43,72),(-22,83),(16,83),(41,58),(112,58),(129,43),(119,14),
               (32,14),(17,-1),(-16,1),(-27,20),(-43,24)],41,'iron')
        panel([(-45,76),(16,76),(40,55),(114,55),(125,43),(117,16),(105,15),
               (97,28),(44,28),(35,38),(-38,38)],50,'shell')
        for s in sides:
            block(68,46,29,2,5,'amber',25*s)
        panel([(-39,75),(-16,103),(3,115),(65,115),(59,102),(11,102),(4,80),(-10,74)],42,'mid')
        block(62,119,148,34,14,'iron')
        block(86,128,56,36,8,'black')
        sight(97,151)
        holes = [[(x+u,60+v*(-1)**i) for u,v in [(-16,8),(16,8),(0,-8)]]
                 for i,x in enumerate(range(56,381,27))]
        panel([(13,75),(437,75),(438,58),(421,46),(36,46),(13,58)],40,'trim',holes=holes)
        panel([(110,47),(400,47),(381,25),(273,25),(265,16),(114,16)],36,'iron',
              holes=[rect(x,33,60,10) for x in (161,231,319)])
        block(235,76,417,26,5,'black')
        for u in (115,265):
            block(u,-2,14,39,62,'mid')
        part('drum')
        rod(190,-16,35,135,'iron',n=10)
        for x in (138,242):
            rod(x,-16,38,12,'mid',n=10)
        for s in sides:
            block(142,-16,6,3,5,'amber',s*39)
        part('carriage')
        block(36,83,26,33,19,'mid')
        part('bolt_arrow')
        rod(249,83,5,419,'carbon')
        for axis in (1,2):
            h = 83 if axis == 1 else 0
            panel([(443,h-4),(461,h-14),(502,h),(461,h+14),(443,h+4)],4,'steel',83-h,axis=axis)
            panel([(53,h+3),(64,h+12),(92,h+12),(117,h+3)],2,'mid',83-h,axis=axis)
        for s,side in zip(sides,'lr'):
            part()
            block(410,48,60,55,18,'mid',s*40)
            rod(421,65,9,62,'steel',56*s,2,6)
            part('limb_'+side)
            rod(421,65,19,29,'iron',56*s,2)
            panel([(404,48*s),(433,45*s),(445,54*s),(444,80*s),(419,107*s),(389,91*s)],
                  34,'shell',72,axis=2)
            spar = [(399,75),(430,81),(409,121),(381,159),(349,195),(304,237),
                    (278,261),(263,250),(293,220),(329,183),(359,145),(383,106)]
            for h in (69,97):
                panel([(a,b*s) for a,b in spar],10,'carbon',h,axis=2)
            rod(275,83,9,48,'steel',253*s,2,6)
            part('cam_'+side)
            rod(275,83,36,11,'mid',s*253,2,10)
            rod(275,83,25,13,'iron',s*253,2,8)
            part('string_'+side)
            cable([(275,253*s,83),(36,8.5*s,83)],1.8,'carbon',5)
        part()

    if asset in ('peregrine','harrier'):
        rifle(asset == 'harrier')
    elif asset == 'fagulha':
        rail()
    elif asset == 'virote':
        crossbow()
