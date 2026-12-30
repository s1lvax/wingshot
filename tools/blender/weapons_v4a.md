# R700 Scout, WA-200 and 1894 Ranger

`weapons_v4a.py` runs the kit of `weapons_v3.py` as it is (axes, atlas, bake, export, studio) and adds three builders.
Read `weapons_v3.md` first: axes, folders, modes, import settings and checks are the same.

## Rebuild

From the Godot project root, one weapon at a time, with a scratch folder of your own:

```bash
lab="$(realpath ../..)"; blender="$lab/tools-ext/blender/blender"
scratch="$lab/weapons-v4a-bake"; pictures="$lab/weapons-v4a-renders"; mkdir -p "$scratch" "$pictures"
export OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=4
v4a() { nice -n 19 ionice -c3 "$blender" -b -t 4 --factory-startup --python-exit-code 1 -P tools/blender/weapons_v4a.py -- "$1" "$2" "$scratch" "$pictures"; }

for id in merlin kestrel acor; do
    v4a $id bake
    nice -n 19 python3 -B tools/blender/pack_weapons_v4a.py $id --share "$scratch/$id-carbon"
    nice -n 19 python3 -B tools/blender/fit_grip.py $id
    v4a $id render
done
python3 -B tools/blender/weapons_v4a_sheet.py "$pictures"
```

`v4a $id preview` draws two quick views and names what is heavy. `far` with `--far-only` redoes the distance model alone.
Then import, and `tools/ui/bake_wire.gd` for the drawings in the menus.

## What moves

Metres and degrees in the engine's axes, off the part's own place. The clips in `scripts/weapons/view/sets/` keep inside these:
past them, metal meets metal.

| Weapon | Part | Travel |
|---|---|---|
| merlin | `barrel` tube, vented sleeve, brake | +Z 10 mm, 2 mm forward |
| | `bolt` | lift 58° about −Z, then +Z 70 mm along its track; the lugs hold it shut until the handle is up |
| | `mag` | down out of an open well, a round showing at the lips |
| kestrel | `barrel` gas block, spring, rods | +Z 22 mm, 1.5 mm forward; the tube itself stands still |
| | `bolt` handle, bar, carrier | +Z 60 mm |
| | `mag` | with its window, `inspection_glass`, on it |
| acor | `lever` | 61° about X |
| | `bolt` | +Z 83 mm, out over the wrist and the hammer |
| | `hammer` | cocked at rest; −36° fallen; down 28° under the bolt: free of it up to 14 mm, right down from 27 mm |
| | `carrier` | 11° about X once the bolt is past it |
| | `gate` | 32° inward about Z |

Lenses and the magazine's window are meshes of their own with a blended material (`eyepiece_glass`, `objective_glass`,
`inspection_glass`), so no skin is painted over them.

## Attachments

Without a socket the game looks for a place itself (`AttachVisuals.gd`), and finds the wrong ones here: a vent in the Ranger's
fore-end, the WA-200's moving gas block, the loop of the lever.

- `anchor_laser` lies on the left wall of each fore-end, its −Y out of the wall and its −Z down the bore, clear of the left hand
  in every move but one: the WA-200's inspect, where the hand is on the gas block.
- `acor` `anchor_floorplate` puts the magazine shoe on the belly ahead of the lever. The open lever passes 6 mm behind it.

## Hands

`merlin` `l_bolt` and `l_drive` and `kestrel` `l_mag`, `l_smack` and `l_handle` are finished: their joints are written out in
`holds.py` as `angles`. `FAST` keeps such a hold as it is when it is fitted again; `SOFT` lets it give way where the metal is in it.

The fitter sees a rifle at rest. A hand that goes along with a part has to be looked at where the part goes as well:

- `kestrel` `l_support` is fitted with the gas block run back, because the block passes the fingers on every shot.
- `kestrel` `l_handle` has its idle fingers folded away: straight, they run into the receiver as the bolt is drawn.
- `acor` `r_crack` is for a lever let down by some 15° to 20°. `r_lever` is right from 35° on; below that its palm is in the stock.
  So the hand keeps the grip until the lever moves, swings 2 to 3 cm out round the stock (`via`) and has the lever at about 45°, and
  the same way home: `shot`, `reload_end_dry`, `draw` and `inspect`. After the last shot the lever stays down and the way back is 9 cm out.
  Its way from the grip to the lever takes 0.06 s and must stay above 0.05: that is how far one slow frame takes another player's body,
  and a frame that jumps over the whole way leaves the hand by the grip.
- `merlin` `l_drive` has the edge of the palm in the tang, behind the hand. Clear of it, the forearm would lie across the knob,
  which `test_view_bolt_feel` does not allow.

The fitter also sees only the first 16 cm of the sleeve. `kestrel` `r_safe`, `merlin` `r_off` and `acor` `r_crack` hold a rifle that is
turned over, and have an `elbow` of their own: with the one of the grip, the sleeve would come through the open stock.
