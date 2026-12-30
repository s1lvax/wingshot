# Kinetic weapon assets

The builder takes dimensions in millimetres as forward, right, up. In Blender
these become −X, +Y, +Z. The GLBs and JSON use Godot metres with +X right,
+Y up and −Z forward. Anchor and pivot coordinates are in weapon space at rest.
A child such as a cam uses a parent-relative translation in the GLB.

## Rebuild

Run from the Godot project root with Blender 4.5, Python, NumPy and Pillow.
The hand solver also uses the dependencies of `fit_grip.py`. The two output
directories below are siblings of the checkout group in the WINGSHOT lab.
Keep the scratch directory exclusive to this job.

```bash
set -eu
lab="$(realpath ../..)"
blender="$lab/tools-ext/blender/blender"
scratch="$lab/weapons-v3-bake"
pictures="$lab/weapons-v3-renders"
mkdir -p "$scratch" "$pictures"
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=4
build_weapon_v3() {
    nice -n 19 ionice -c3 "$blender" -b -t 4 --factory-startup --disable-autoexec \
        --python-exit-code 1 --python tools/blender/weapons_v3.py -- \
        "$1" "$2" "$scratch" "$pictures"
}

for id in peregrine harrier fagulha virote; do
    shared="$scratch/$id-carbon"
    test ! -e "$shared"
    build_weapon_v3 "$id" bake
    nice -n 19 ionice -c3 python3 -B tools/blender/pack_weapons_v3.py "$id" --share "$shared"
    rm -r -- "$shared"
    nice -n 19 ionice -c3 python3 -B tools/blender/fit_grip.py "$id"
    build_weapon_v3 "$id" render
done
nice -n 19 ionice -c3 python3 -B tools/blender/weapons_v3_sheet.py "$pictures"
```

The carbon pass makes one atlas, material ID map, mask, tangent normals,
per-part ambient occlusion and three wear probes. The packer reads those
files in place for every finish. The hidden mask removes degenerate or
duplicate faces only. A surface behind a moving part must still be present
when the part opens. The packer checks each finished GLB's winding, bounds,
pivots, triangle counts and texture dimensions before it writes the JSON.

The 1K world model keeps the hero UVs. The 256 px distance model uses
hand-authored silhouettes and a padded material atlas. For a distance-only
iteration, run the builder with `far` and the packer with `--far-only` on an
existing set. Godot names extracted JPEGs using both the file and embedded
image names. Keep the existing `_lod` image suffix inside the far files.

## Import and check

Keep the extracted JPEGs and their import settings in version control. Hero
base colour and ORM use high-quality VRAM compression. Normals use the normal
map preset. Leave 3D compression detection off for every map.

```bash
mkdir -p .godot/xdg
XDG_DATA_HOME="$(mktemp -d "$PWD/.godot/xdg/import-XXXXXX")" \
    nice -n 19 ionice -c3 godot --headless --audio-driver Dummy --path . --import
for suite in test_holds test_bolts test_view_times test_arms_wave3 test_view_sidearms \
             test_same_body test_loadouts_perks test_weapons_v3; do
    XDG_DATA_HOME="$(mktemp -d "$PWD/.godot/xdg/$suite-XXXXXX")" \
        nice -n 19 ionice -c3 tests/run.sh --only "$suite"
done
```

## Animation handoff

The JSON `parts` table and GLB node extras give the motion for each component.
Translate from the rest transform along local +Z for rifle recoil. The M95 .50
thermal housing hinges around +X and starts engaged. The TAC-15 drum indexes
in 45° steps about Z. Both cams follow their limbs while the strings stay in
weapon space for the existing stretch solver. The AWX-338 window follows its
magazine and the M95 .50 front lens its thermal housing. Those panes, both
AWX-338 lenses and the M95 .50 eyepiece have glass materials of their own
(`GLASS` in the packer), so no skin is painted over them. The XM-9 RAIL keeps
the independent emissive meshes used by the charge animation and the pack skin
shader.

## The two rifles

The AWX-338 and the M95 .50 are lofted shells (`hull`, `loft`) with their
openings milled afterwards. Blender clamps every bevel of a mesh to its
shortest edge, and a boolean leaves edges of a hair's width, so a bevel after a
cut collapses and shades as a smear. `port` cuts with a mill that carries the
chamfer itself, `settle` applies the cuts and marks the hard edges, and `way`
bores last. Bevel before the first cut or not at all.

`anchor_laser` lies in a flush socket on the left of each fore-end. Its −Z is
the beam and its −Y points out of the wall, because the laser unit is mounted
with its foot at the anchor's origin.

Both fore-ends and the M95 .50 thermal hood are hollow, and `fit_grip.py` reads
the space inside as air: it will lay fingers through a 3 mm wall. The two
`l_support` holds and `l_hood` were solved with the hollows filled in, and
`holds.py` pins them to that pose with a high `stiff`, `hold` and `loose`.
Do not relax those numbers without filling the shell first.
`l_hood` was solved together with its `turn`, `about` and `elbow`. They keep the
forearm off the bolt knob and its open end out of the picture through the whole
inspect, so change them together.
