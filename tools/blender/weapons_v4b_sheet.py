"""The 870 Slug, the R-357, the DB-45 and the Karambit on one sheet, laid out as the v3 prototypes are. Pass the render
directory and the picture to write."""
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.dont_write_bytecode = True
import weapons_v3_sheet as v3
from weapons_v4b_far import LABELS

v3.LABELS.update(LABELS)
v3.MECHANISMS[:] = ['BREECH OPEN, PUMP AT ITS STOP', 'CRANE OUT, SIX IN THE DRUM', 'BROKEN OPEN, ONE HAMMER DOWN', 'BEVELS, SPINE AND SCALES']


def main(directory, target):
    sheet = Image.new('RGB', (3780, 3022), '#0a0e12')
    draw = ImageDraw.Draw(sheet)
    draw.text((62, 38), 'WINGSHOT', font=v3.font(107, True), fill=v3.SILVER)
    draw.text((567, 95), 'COMPACT WEAPONS   /   V4', font=v3.font(35), fill=v3.GOLD)
    draw.text((3707, 104), 'CARBON     GILT     EMBER', font=v3.font(28), fill=v3.MUTED, anchor='ra')
    for i, weapon in enumerate(LABELS):
        board = v3.showcase(directory, weapon, i)
        bar = ImageDraw.Draw(board)                                             # (the close-up ends here: on a bar, not in the air)
        bar.rectangle((1865, 1020, 3100, 1105), fill='#10151a')
        v3.label(bar, 1920, 1046, v3.MECHANISMS[i], v3.SILVER)
        if weapon == 'karambit':                                                # (nothing on it moves: no count of it)
            bar.rectangle((2560, 40, 3100, 130), fill='#10151a')
        board = board.resize((1816, 1318), Image.Resampling.LANCZOS)
        sheet.paste(board, (60+(i % 2)*1844, 212+(i//2)*1350))
    draw.line((60, 2900, 3719, 2900), fill=v3.HAIRLINE, width=2)
    draw.text((60, 2938), 'ASSEMBLY STUDIES     /     01 – 04', font=v3.font(24), fill=v3.MUTED)
    draw.text((3720, 2938), 'BLENDER 4.5    /    CYCLES     +     glTF 2.0', font=v3.font(24), fill=v3.MUTED, anchor='ra')
    sheet.save(target, quality=95, subsampling=0)


if __name__ == '__main__':
    main(Path(sys.argv[1]), sys.argv[2])
