# Compact weapons: 870 Slug, R-357, DB-45, Karambit

`weapons_v4b.py` builds `brecha`, `shrike`, `estalo` and `karambit` with the
drawing tools, the bake and the export of `weapons_v3.py`; `weapons_v4b_far.py`
holds their anchors, pivots, stencils and distance models. Units and axes are
those of [weapons_v3.md](weapons_v3.md): millimetres as forward, right, up in
the builder, Godot metres in the GLBs.

The anchors and pivots are the ones the older models had, to the last digit.
Sights, hands, muzzle flash, casings and the third person all go by them, and
`tests/test_weapons_v4b.gd` holds the numbers.

## Rebuild

From the project root, one weapon after another. The scratch directory is a
sibling of the checkout group in the WINGSHOT lab; each bake is about 150 MB.

```bash
set -eu
lab="$(realpath ../..)"
scratch="$lab/weapons-v4b-bake"
pictures="$scratch/pictures"
mkdir -p "$pictures"
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=4
build() {
    nice -n 19 ionice -c3 "$lab/tools-ext/blender/blender" -b -t 4 --factory-startup \
        --disable-autoexec --python-exit-code 1 --python tools/blender/weapons_v4b.py -- \
        "$1" "$2" "$scratch" "$pictures"
}

for id in brecha shrike estalo karambit; do
    build "$id" bake
    nice -n 19 ionice -c3 python3 -B tools/blender/pack_weapons_v4b.py "$id" --share "$scratch/$id-carbon"
    rm -r -- "$scratch/$id-carbon"
    build "$id" render
done
nice -n 19 ionice -c3 python3 -B tools/blender/weapons_v4b_sheet.py "$pictures" "$pictures/sheet.jpg"
```

`preview` draws three quick pictures without a bake. For the distance model
alone: `far`, then the packer with `--far-only`. The packer refuses a file with
an inverted triangle, a moved pivot, a wrong map size or a count over budget.

The Karambit needs no `fit_grip.py`: its hand is written in `KnifeMoves.gd`.
The guns do: `fit_grip.py brecha shrike estalo` lays their hands again, and
rewrites only their rows in `assets/models/hands/`. Then import, and draw the
wire pictures again (`tools/ui/weapons_changed.sh`; keep only these four).

## What moves

| Weapon | Part | Way |
| --- | --- | --- |
| 870 Slug | `pump`, `bolt` | back .080 and .086 |
| | `safety` | the lock's slide: back .012 while the breech is not shut |
| | `shell_port` | the brass lifter: up 22° |
| R-357 | `hammer` | drawn at rest; −39° is down |
| | `crane` > `cylinder` > `rounds` | out 100°; 60° a chamber; whole cartridges back .016 |
| | `latch` | back .0032 |
| DB-45 | `barrel` > `ejector`, `shells` | down 46°; back .014 |
| | `hammer_l`, `hammer_r` | drawn at rest; −40° is down |
| | `latch` | 17° |

Hammers, barrels and the drum are modelled open to view: there are chambers,
cartridge heads and strikers behind every one of them.
