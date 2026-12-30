"""The sheets of the R700 Scout, the WA-200 and the 1894 Ranger, in the layout of weapons_v3_sheet.py.

    weapons_v4a_sheet.py <pictures>              the models, from the pictures of `weapons_v4a.py <id> render`
    weapons_v4a_sheet.py --moments               what to give `tests/lab_view.gd --freeze` for the moves
    weapons_v4a_sheet.py <pictures> <frames>     the moves, from the folder that wrote
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
import weapons_v3_sheet as K
from weapons_v3_sheet import ASSETS, GOLD, HAIRLINE, MUTED, SILVER, font, light_table, put

K.LABELS = {'merlin': ('R700 SCOUT',), 'kestrel': ('WA-200',), 'acor': ('1894 RANGER',)}
K.MECHANISMS = ['TURNBOLT AND LUG TRACK', 'GAS BLOCK AND SIGHT LINE', 'HAMMER, GATE AND CARRIER']
TIERS = [('', 'HERO', 'triangles_total', 2048), ('_lod', 'WORLD', 'triangles_lod', 1024), ('_far', 'DISTANCE', 'triangles_far', 256)]

# weapon -> (move, seconds, what to see)
MOMENTS = {
    'merlin': [('shot', .02, 'barrel 10 mm back'), ('shot', .25, 'bolt 70 mm back, case out'), ('shot:dry', .42, 'last one: left open'),
               ('draw', .18, 'up in one hand'), ('draw', .285, 'dropped into the other'), ('reload', .48, 'stripped off, thrown'),
               ('reload', 1.07, 'rocked in nose first'), ('reload_dry', 1.205, 'bolt run home'), ('inspect', .45, 'light along the truss'),
               ('inspect', 1.55, 'to its stop, the round shows'), ('inspect', 1.865, 'thrown home'), ('inspect', 2.55, 'tossed')],
    'kestrel': [('shot', .022, 'gas block 22 mm back'), ('shot', .052, 'bolt open, case out'), ('shot:dry', .30, 'last one: caught open'),
                ('draw', .12, 'off the shoulder'), ('draw', .235, 'slapped level'), ('reload', .56, 'tugged out'),
                ('reload', 1.62, 'slapped home'), ('reload_dry', 1.70, 'fist behind the handle'), ('inspect', .78, 'block drawn on its spring'),
                ('inspect', 1.12, 'a slap from below'), ('inspect', 2.2, 'bolt 60 mm back'), ('inspect', 2.43, 'let fly')],
    'acor': [('shot', .05, 'hammer down'), ('shot', .26, 'lever 61 deg, carrier up'), ('shot:dry', .42, 'last one: left open'),
             ('draw', .10, 'swung on its lever'), ('draw', .30, 'shut by the stop'), ('reload_shell', .12, 'a round to the gate'),
             ('reload_shell', .235, 'thumbed in'), ('reload_end_dry', .17, 'lever slammed'), ('inspect', .65, 'thumb on the gate'),
             ('inspect', 1.55, 'cracked, hammer under it'), ('inspect', 2.1, 'let go of'), ('inspect', 2.6, 'and round')],
}


def tiers(directory, w, h):
    """All three sizes of each, with what they cost."""
    board = light_table(w, h)
    draw = ImageDraw.Draw(board)
    for i, weapon in enumerate(K.LABELS):
        data = json.loads((ASSETS/'models/weapons'/(weapon+'_carbon.json')).read_text())
        y = 40+i*(h-40)//3
        draw.text((48, y), K.LABELS[weapon][0], font=font(52, True), fill=SILVER)
        for j, (suffix, name, count, size) in enumerate(TIERS):
            x, cell = 40+j*(w-60)//3, (w-60)//3-20
            put(board, directory, weapon, {'': 'left'}.get(suffix, suffix[1:]), (x, y+72, cell, 226))
            draw.text((x+8, y+320), f'{name}  {data[count]:,}', font=font(23), fill=GOLD)
            draw.text((x+8, y+352), f'4 maps at {size} px', font=font(19), fill=MUTED)
    return board


def models(directory):
    sheet = Image.new('RGB', (3780, 3022), '#0a0e12')
    draw = ImageDraw.Draw(sheet)
    draw.text((62, 38), 'WINGSHOT', font=font(107, True), fill=SILVER)
    draw.text((567, 95), 'KINETIC PROTOTYPES   /   V4A', font=font(35), fill=GOLD)
    draw.text((3707, 104), 'CARBON     GILT     EMBER', font=font(28), fill=MUTED, anchor='ra')
    for i, weapon in enumerate(K.LABELS):
        board = K.showcase(directory, weapon, i).resize((1816, 1318), Image.Resampling.LANCZOS)
        sheet.paste(board, (60+(i%2)*1844, 212+(i//2)*1350))
    sheet.paste(tiers(directory, 1816, 1318), (60+1844, 212+1350))
    draw.line((60, 2900, 3719, 2900), fill=HAIRLINE, width=2)
    draw.text((60, 2938), 'RIFLES     /     01 – 03', font=font(24), fill=MUTED)
    draw.text((3720, 2938), 'BLENDER 4.5    /    CYCLES     +     glTF 2.0', font=font(24), fill=MUTED, anchor='ra')
    sheet.save(directory/'weapons_v4a_sheet.jpg', quality=93, subsampling=0)


def moves(directory, frames):
    w, h, gap, head, foot = 632, 356, 8, 66, 34
    sheet = Image.new('RGB', (6*(w+gap)-gap, 3*(head+2*(h+foot))), '#10151a')
    draw = ImageDraw.Draw(sheet)
    n = 0
    for i, weapon in enumerate(MOMENTS):
        top = i*(head+2*(h+foot))
        draw.text((16, top+4), K.LABELS[weapon][0], font=font(50, True), fill=SILVER)
        for k, (move, t, note) in enumerate(MOMENTS[weapon]):
            x, y = (k%6)*(w+gap), top+head+(k//6)*(h+foot)
            sheet.paste(Image.open(frames/f'fz_{n:02d}_eye.png').convert('RGB').resize((w, h), Image.Resampling.LANCZOS), (x, y))
            draw.text((x+8, y+h+5), f"{move.replace(':', ' ').replace('_', ' ')} {t:.2f} s   {note}", font=font(17), fill=GOLD)
            n += 1
    sheet.save(directory/'weapons_v4a_anim_sheet.jpg', quality=92, subsampling=0)


if __name__ == '__main__':
    if sys.argv[1] == '--moments':
        print(','.join(f'{w}:{move}@{t}' for w, rows in MOMENTS.items() for move, t, _ in rows))
    elif len(sys.argv) > 2:
        moves(*map(Path, sys.argv[1:3]))
    else:
        models(Path(sys.argv[1]))
