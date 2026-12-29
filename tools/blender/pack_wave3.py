"""Pack ASTRA's bakes with wear and projected markings. Python, arguments as for astra_wave3.py except mode."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.dont_write_bytecode = True
import wspack as W

asset, finish, scratch = sys.argv[1:]
work = Path(scratch) / (asset + '-' + finish)
meta = json.loads((work / 'meta.json').read_text())
ui = Path(__file__).resolve().parents[2] / 'assets/ui'
maps = W.maps(str(work), 1.16 if asset == 'supply_case' else .74)
color = maps['basecolor']
orm = maps['orm']
mask = np.load(work / 'cover.npy')
lo = np.array(meta['wear']['lo'], np.float32)
hi = np.array(meta['wear']['hi'], np.float32)
x, y, z = np.moveaxis((lo + np.load(work / 'wear3.npy') * (hi-lo))*1000, -1, 0)
x = -x
rng = np.random.default_rng(625)
noise = rng.random(mask.shape, dtype=np.float32)
grain = np.load(work / 'wear1.npy')[...,1].astype(np.float32)
color *= (1 + .18*(grain-.5) + .076*(noise-.5))[..., None]
orm[...,1] += .11*(noise-.5)


def stamp(pic, u, v, cx, cy, width, height, area, ink):
    # Project onto the real object, so a word spanning UV islands stays aligned.
    ix = ((u-cx)/width + .5)*pic.width
    iy = ((cy-v)/height + .5)*pic.height
    on = mask & area & (ix >= 0) & (ix < pic.width) & (iy >= 0) & (iy < pic.height)
    density = np.asarray(pic)[iy[on].astype(int), ix[on].astype(int)]/255
    a = density * (.98 - .14*noise[on]) * (grain[on] > .36)
    color[on] += a[:,None]*(np.array(ink) - color[on])
    orm[on,1] += a*(.45-orm[on,1])
    orm[on,2] += a*(.23-orm[on,2])


def text(label, *args):
    font = ImageFont.truetype(str(ui/'fonts/bigshoulders-stencil-var.ttf'), 180)
    font.set_variation_by_name('Bold')
    pic = Image.new('L', (2048,270))
    ImageDraw.Draw(pic).text((12,8),label,font=font,fill=255)
    stamp(pic.crop(pic.getbbox()), *args)


white, dark = [.96,.94,.87], [.1,.12,.17]
if asset == 'butterfly':
    accent = {'carbon':[.84,.89,.92], 'ember':[1,.46,.08], 'gilt':[1,.77,.32]}[finish]
    # The grind shows both the belt tracks and a narrow temper line. Keep the
    # runout of the bevel proportional as the blade approaches the tip.
    wall = np.interp(x, [85,96,114,135,148,156,165,172,181,186],
                     [1.95,1.9,1.85,1.8,1.75,1.62,1.38,1.06,.48,.01])
    slope = np.abs(y)/np.maximum(.01,wall)
    blade = mask & (x > 85) & (z < 1.8) & (slope < 1.04)
    lines = rng.random(2048, dtype=np.float32)[((x+z*.14)*5).astype(int) % 2048]-.5
    temper = .37 + .026*np.sin(x*.71) + .014*np.sin(1.69*x)
    t = W.sstep(.026,-.02,slope-temper)
    sheen = .77 + lines*.18 + .10*t + .055*np.cos(x*.17) + .06*(grain-.5)
    sheen[slope < .25] = .98
    color[blade] = sheen[blade,None]*np.array([.92,.966,1.])
    orm[blade,1] = (.31 + .12*lines - .09*t)[blade]
    orm[blade,2] = .85
    # A broken chevron in the dark flat above the ground edge.
    ons = (x > 85) & (x < 165) & (slope > .96) & mask
    band = 6.9 - .0006*(x-114)**2
    for i in range(3):
        q = x + z*.61 - (105+3.4*i)
        color[ons & (q > 0) & (q < 2.15) & (z > 3.2) & (z < 7.7)] = accent
    color[ons & (x > 113) & (z < band) & (z > band - (164-x)*.041)] = accent
    color[ons & (x > 117) & (z < band-2.65) & (z > band-3.1) & (x < 147)] = accent
    for s in (-1,1):
        text('WS  /  07', x*s, z, 92*s, 5.2, 14, 3.4, ons & (s*y>0), white)
elif asset == 'supply_case':
    # Case coordinates in the bake: x is depth, y is width.
    top = z > 221
    badge = Image.open(ui / 'wingshot.png').convert('RGB').crop((20,119,492,384))
    stamp(badge.convert('L').point(lambda k: 255 if k>90 else 0), y,x,0,31,168,96,top,white)
    text('WINGSHOT',y,x,0,-44,174,33,top,white)
    text('S U P P L Y    /    0 7',y,x,0,-77,137,13,top,white)
    text(finish.upper(),y,z,0,186,134,25,x < -154,white)
    for s in (-1,1):
        # Split stencil stripes on the two bumpers.
        for i in range(4):
            cut = np.abs(x - .52*(np.abs(y)-232) - i*20+33)<5.4
            color[cut & (z>226) & (np.abs(y-232*s)<15)] = [.89,.66,.29]
elif asset == 'attach_laser':
    for s in (-1,1):
        text('LX-03',x*s,z,4*s,-15.7,10,3.8,s*y>14.7,dark)
elif asset == 'attach_ext_mag':
    text('WS  +', x,-y,0,0,31,12,z>2,white)

for name in ['basecolor','orm']:
    maps[name] = W.dilate(np.clip(maps[name],0,1),mask,12)
stem = asset + '_' + finish if asset == 'butterfly' else asset
W.pack(work/'geom.glb', work/'packed.glb', stem, maps, meta['bake_size'])
if asset == 'butterfly':
    meta['triangles_lod'] = W.pack(work/'geom_lod.glb', work/'lod.glb', stem+'_lod', maps, 1024)
    for p in meta['parts'].values():
        p['pivot'] = [round(k,6) for k in p['pivot']]
    (work / 'packed.json').write_text(json.dumps(meta, indent=1))
