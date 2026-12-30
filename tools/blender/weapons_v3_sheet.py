"""Assemble the six Cycles views per weapon. Pass the render directory."""
import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageOps

sys.dont_write_bytecode = True
from weapons_v3_finish import LABELS

ASSETS = Path(__file__).resolve().parents[2]/'assets'
FONTS = ASSETS/'ui/fonts'
GOLD = '#ffae2e'
SILVER = '#e6eced'
MUTED = '#9babb7'
HAIRLINE = '#37434d'
MECHANISMS = ['STRAIGHT-PULL ACTION', 'THERMAL OBJECTIVE', 'INDUCTION CHANNEL', 'SPLIT LIMB AND CAM']


def font(n, title=False):
    f = ImageFont.truetype(str(FONTS/('bigshoulders-var.ttf' if title else 'b612mono-regular.ttf')),n)
    if title:
        f.set_variation_by_name('Bold')
    return f


def light_table(w,h):
    y,x = np.ogrid[-1:1:complex(h),-1:1:complex(w)]
    light = np.maximum(0,1.05-x*x*.68-(y+.18)**2*.52)
    values = np.array([18,23,29])+light[...,None]*np.array([17,20,23])
    return Image.fromarray(values.round().astype(np.uint8))


def put(sheet, directory, weapon, angle, xywh):
    x,y,w,h = xywh
    photo = Image.open(directory/(weapon+'_'+angle+'.png')).convert('RGBA')
    if angle=='detail':
        photo = ImageOps.fit(photo,(w,h),method=Image.Resampling.LANCZOS)
    else:
        photo = photo.crop(photo.getbbox())
        photo = ImageOps.contain(photo,(w,h),method=Image.Resampling.LANCZOS)
    at = (x+(w-photo.width)//2,y+(h-photo.height)//2)
    if angle!='detail':
        mask = photo.getchannel('A').filter(ImageFilter.GaussianBlur(14)).point(lambda i:i*.5)
        sheet.paste((0,0,0),(at[0]+4,at[1]+24,at[0]+4+photo.width,at[1]+24+photo.height),mask)
    sheet.paste(photo,at,photo)


def label(draw,x,y,value,ink=MUTED):
    draw.rectangle((x,y+5,x+6,y+23),fill=ink)
    draw.text((x+22,y),value,font=font(24),fill=ink)


def showcase(directory,weapon,i):
    data = json.loads((ASSETS/'models/weapons'/(weapon+'_carbon.json')).read_text())
    sheet = Image.new('RGB',(3100,2250),'#10151a')
    draw = ImageDraw.Draw(sheet)
    draw.rectangle((0,0,3100,6),fill=GOLD)
    draw.text((66,48),f'0{i+1}',font=font(78,True),fill=GOLD)
    draw.text((186,20),LABELS[weapon][0],font=font(111,True),fill=SILVER)
    for x,k,v in [(1790,'LENGTH',f"{round(data['length_m']*1000)} mm"),
                  (2175,'TRIANGLES',f"{data['triangles_total']:,}"),
                  (2580,'MOVING PARTS',f"{len(data['parts']):02}")]:
        draw.text((x,48),k,font=font(21),fill=MUTED)
        draw.text((x,78),v,font=font(37),fill=SILVER)
    sheet.paste(light_table(1860,932),(0,173))
    sheet.paste(light_table(1235,932),(1865,173))
    put(sheet,directory,weapon,'three_quarter',(43,243,1774,817))
    label(draw,64,204,'CARBON',GOLD)
    put(sheet,directory,weapon,'detail',(1865,173,1235,847))
    label(draw,1920,1046,MECHANISMS[i],SILVER)
    for j,(angle,text,tint) in enumerate([('left','LEFT',MUTED),('right','RIGHT',MUTED),
                                         ('gilt','GILT','#e5c27b'),('ember','EMBER','#e86b4a')]):
        x,y = (j%2)*1553,1111+(j//2)*553
        sheet.paste(light_table(1547,547),(x,y))
        label(draw,x+64,y+30,text,tint)
        put(sheet,directory,weapon,angle,(x+55,y+73,1437,440))
    sheet.save(directory/(weapon+'_showcase.png'))
    return sheet


def main(directory):
    overview = Image.new('RGB',(3780,3022),'#0a0e12')
    draw = ImageDraw.Draw(overview)
    draw.text((62,38),'WINGSHOT',font=font(107,True),fill=SILVER)
    draw.text((567,95),'KINETIC PROTOTYPES   /   V3',font=font(35),fill=GOLD)
    draw.text((3707,104),'CARBON     GILT     EMBER',font=font(28),fill=MUTED,anchor='ra')
    for i,weapon in enumerate(LABELS):
        board = showcase(directory,weapon,i)
        board = board.resize((1816,1318),Image.Resampling.LANCZOS)
        overview.paste(board,(60+(i%2)*1844,212+(i//2)*1350))
    draw.line((60,2900,3719,2900),fill=HAIRLINE,width=2)
    draw.text((60,2938),'ASSEMBLY STUDIES     /     01 – 04',font=font(24),fill=MUTED)
    draw.text((3720,2938),'BLENDER 4.5    /    CYCLES     +     glTF 2.0',font=font(24),fill=MUTED,anchor='ra')
    overview.save(directory/'weapons_v3_3d_sheet.jpg',quality=95,subsampling=0)


if __name__ == '__main__':
    main(Path(sys.argv[1]))
