"""Linear PBR samples. These material keys also index the shared ID bake."""

LABELS = {
    # Text, centre (forward, up), width, height, outer wall in mm, then the left side's own centre if it has one.
    'peregrine': ('AWX-338', 236, 66, 58, 12.5, 30),
    'harrier': ('M95 .50', 66, 75.5, 58, 13.5, 35),
    'fagulha': ('XM-9 RAIL', -57, 48, 64, 10.5, 23),
    'virote': ('TAC-15', -3, 60, 44, 11, 25),
}


def palette(finish):
    shell, mid, trim, ti, carbon, lamp = {
        'carbon': ('617386','3e4c59','9daaba','dcb16b','282e35','ffae2e'),
        'gilt': ('e6ddc8','98743d','f7cd77','edc585','1b1a21','ffae2e'),
        'ember': ('8f2935','483239','cf6341','b56644','241e24','ff5317')
    }[finish]
    def p(value,m=.74,r=.33,glow=0):
        c = [int(value[i:i+2],16)/255 for i in (0,2,4)]
        return [v/12.92 if v <= .04045 else ((v+.055)/1.055)**2.4 for v in c],m,r,glow
    return {
        'shell':p(shell,.58 if finish=='gilt' else .68,.33),
        'mid':p(mid,.74,.34), 'trim':p(trim,.81,.28), 'tin':p(ti,.84,.27),
        'iron':p('434a51',.78,.34), 'black':p('22272e',.59,.42),
        'carbon':p(carbon,.23,.47), 'rubber':p('181c21',.04,.68),
        'steel':p('9fa7ad',.88,.26), 'honed':p('d9dee3',.9,.19),
        'brass':p('d8aa61',.85,.27), 'copper':p('ce7643',.8,.26),
        'tape':p('ded6c4',.015,.82), 'glass':p('173348',.58,.105),
        'window':p('485d65',.13,.14),'blue':p('45536d',.87,.31),
        'amber':p(lamp,.13,.23,1), 'cyan':p('38b6c9',.09,.21,1),
        'coil':p('ff842d',.62,.26,.44),
    }
