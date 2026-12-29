# Frame cost

What each part of the game puts into a frame, measured on the merged build.

## How to measure

    WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 sway -c /dev/null &     # off-screen, note its wayland-N
    swaymsg -s <its socket> output '*' mode 1600x900
    tools/light-run.sh wayland-N --cost-report docs/perf/high.md --quality high [--map ribeira] [--only 08]

The run is silent, low priority and one at a time (`tools/light-run.sh`). It starts a Search and Destroy match with
ten players, stops the match, and for each named eye-height view (`LightShots.PLACES`) stands the other nine players
6 m to 24 m in front of the camera: the worst case the targets ask about. The camera is its own, so neither the
menu fly-through nor a death can move it.

Three numbers per view and per owner, read from the engine's own counters for the main view:

- **view**: draw calls and triangles of the picture itself;
- **shadow**: the same things drawn again into the shadow maps (once per sun cascade, plus the camp lamps);
- **frame**: everything the engine drew that frame, which adds the first-person weapon view, its shadow passes and the interface.

For the per-owner rows the tool shows one owner at a time and hides the rest. Owners come from the scene tree:
`Architecture` and `Props` under the map, each kind of thing under `Dressing`, `FarWorld`, the camp lights and air
effects under `Atmosphere`, the bodies, the combat effects.

## Targets (ten players, 1600x900, worst view)

| level | draw calls | triangles | notes |
|---|---:|---:|---|
| High | under 1,200 | under 600,000 | |
| Low | under 500 | under 250,000 | no real-time bounce light, short shadows |

## Round three

| level | target draws | worst now | end of round two | target triangles | worst now | end of round two |
|---|---:|---:|---:|---:|---:|---:|
| High | 1,200 | **662** (06_largo_do_mercado) | 734 | 600,000 | **1,907,195** (06_largo_do_mercado) | 2,118,548 |
| Low | 500 | **353** (08_praca) | 625 | 250,000 | **1,144,816** (04_escadaria) | 1,486,980 |

- High: all sixteen views, [perf/high.md](perf/high.md), taken before the last merge of `integ` (the HUD still at 122 draws
  and the dressing before its last cut), so it should now be lower.
- Low: on the merged build with the river fog fully in, twelve of the sixteen views (01 to 12); the run was stopped
  by its time limit on a loaded machine, so there is no per-owner table for it. 217 to 353 draws; the HUD is 33 to 38.
- Low is inside its draw-call target. Both levels are still far over on triangles: on Low the bodies and the
  first-person weapon (215k on its own) are most of what is left.

What the three ideas cost:

| idea | draws | triangles | notes |
|---|---:|---:|---|
| river fog | 1 while the fog is in, 0 otherwise | 2 | one full-screen pass, 8 steps a pixel (4 on Low, no moving banks). GPU time not measured: needs a quiet machine |
| screen at speed | 0 | 0 | six more reads of the picture in the final pass, only above a sprint. Off on Low and under Reduce motion |
| wind | 0 | 0 | two shader values and the dust's direction, set once a round |
| bars of sunlight in the halls | 1 a hall | about 90 a hall | |
| lights in the covered passages | 0 | 0 | 13 small lights without shadows |

## End of round two

Full tables: [perf/high.md](perf/high.md), [perf/low.md](perf/low.md). Before: [perf/before-high.md](perf/before-high.md),
[perf/before-low.md](perf/before-low.md). The "before" tables were taken while the tool's camera was being turned to
face north by the weapon rig (see the note at the end), so they are the same fourteen positions but not the same
directions; the comparison of totals is fair in size, not view for view.

| level | target draws | worst now | before | target triangles | worst now | before |
|---|---:|---:|---:|---:|---:|---:|
| High | 1,200 | **734** (08_praca) | 962 | 600,000 | **2,118,548** (06_largo_do_mercado) | 3,097,218 |
| Low | 500 | **625** (08_praca) | 839 | 250,000 | **1,486,980** (08_praca) | 2,526,364 |

High is inside its draw-call target. Low is 125 draw calls over, and both levels are far over on triangles.
What is left, largest first (High; view + shadow passes):

| owner | draws | triangles | whose | what would fix it |
|---|---:|---:|---|---|
| nine bodies in view | 6 to 24 + 37 to 59 | 239k to 374k + 508k to 750k | CHARS | a body is about 40k triangles at 6 m to 24 m and is drawn again in every shadow pass at full detail. A shadow-only body of 2k to 3k triangles and a coarser level from about 10 m would take a million triangles out of this frame |
| first-person weapon and arms | 15 | 215k | ARMS | 215k triangles for one weapon and two arms, every frame, on every level. 40k would not be seen |
| architecture | 17 to 204 + 0 to 54 | 25k to 193k + 0 to 10k | MAP, LIGHT | done on this side: shadows are one box mesh, pieces are 32 m and are dropped behind blocks |
| dressing, unnamed meshes (wrecks, big props) | 0 to 9 + 0 to 26 | 0 to 45k + 0 to 105k | DRESS | coarser shadow casters; name the nodes so the report can tell them apart |
| dressing, tree trunks | 1 + 2 | 38k + 75k | DRESS | one mesh for the whole map, never culled: cut it into the same chunks as the rest and stop it casting on Low |
| props | 0 to 3 + 0 to 10 | 0 to 17k + 0 to 59k | DRESS / MAP | shadow from a box, not the model |
| dressing, sandbags | 0 to 3 + 0 to 11 | 0 to 9k + 0 to 33k | DRESS | 3k triangles a pile: a coarser model, no shadow below High |
| dressing, tree crowns | 1 + 2 | 11k + 23k | DRESS | as the trunks |
| interface | 122 | | UI | 122 draw calls for the HUD alone, a quarter of the Low budget: fewer separate panels, shared textures |
| dressing, signs / wall lamps / decals / grass / puddles | up to 18 / 16 / 15 / 13 / 11 | small | DRESS | one mesh per chunk for each; wall lamps are still one model each |
| far world | 2 | 15k | LIGHT | done |
| air (dust, birds, fog) | 2 + 2 | 13k in shadow | LIGHT | |
| camp light stands | 5 | 1k | LIGHT | done (was 36 + 28) |

Low draws the same dressing as High: `GameConfig.detail_density` (0.35 on Low) is set but nothing thins out yet.

What was cut on the light side this round:

- the sun shadow of all the architecture is one shadow-only mesh made of the map's collision boxes (6.5k triangles)
  instead of 280k triangles drawn once per cascade; the market hall and the station keep their real shadows for the
  bars of their iron roofs;
- the same boxes, shrunk, without the ones at a breach, are occluders: what stands behind a block is not drawn;
- architecture is built in 32 m pieces (was 64 m), so there is something to drop;
- shadow reach and cascades per level: Low 30 m in one cascade, Medium 50 m and High 70 m in two, Ultra 110 m in four;
- dressing and props shorter than 3 m (Low), 1.8 m (Medium), 1 m (High) cast no sun shadow; small meshes without a
  range of their own stop being drawn at 38 m or 65 m (times 0.6 on Low);
- the weapon view drew the whole weapon into every sun cascade (430k to 644k triangles a frame) for a light that
  never reaches it: gone;
- camp light stands are one mesh per material.

## Frame rate

Ten players, 1600x900, RX 7700 XT, six views each (`--light-bench --quick`), run off-screen at the lowest priority.
**The machine was never quiet** (load 9 to 15 on 12 cores, other workstreams rendering at the same time), so these
are floors under load, not the real figures. They need one more run on an idle machine.

| level | load at the start | slowest view | average | GPU ms | CPU render ms |
|---|---:|---:|---:|---:|---:|
| Low | 9.2 | 112 fps | 155 fps | 1.15 | 1.79 |
| Medium | 14.5 | 79 fps | 112 fps | 2.55 | 2.56 |
| High | 11.6 | 118 fps | 128 fps | 3.15 | 1.50 |
| Ultra | 13.9 | 82 fps | 99 fps | 5.84 | 2.15 |

A first High run at load 9.3 gave 18 to 27 fps with 35 ms on the GPU while another workstream was rendering; the
repeat above is the one that stands. Medium below High is the load, not the level.

## Note for anyone with a shot tool

`scripts/weapons/ViewmodelRig.gd` writes its recoil onto the rotation of whichever camera is current, and sets it to
zero when there is none. A tool camera that is not the player's is therefore turned to face north every frame.
Until that is fixed there, hang the tool camera on a parent node and aim the parent (`LightShots._place`), and set
`current` again every frame, because a respawn or a new round hands the view back to the player.

## Before (merged build, start of round two; views facing north, see above)

Full tables: [perf/before-high.md](perf/before-high.md), [perf/before-low.md](perf/before-low.md).

| level | worst view | frame draws | frame triangles | of which shadows | weapon view with its shadows |
|---|---|---:|---:|---:|---:|
| High | 07_mercado | 845 | 3,097,218 | 1,640,251 | 859,244 |
| High (most draws) | 01_cais | 962 | 2,778,582 | 1,237,298 | 644,433 |
| Low | 05_armazem | 828 | 2,526,364 | 1,238,451 | 644,433 |

Draw calls were already inside the High target; triangles were five times over it. Where they were:

| owner | draws (view + shadow) | triangles (view + shadow) | whose |
|---|---:|---:|---|
| first-person weapon and arms | 15 + 30 to 45 | 215k + 430k to 644k | ARMS |
| nine bodies in view | 18 + 38 to 64 | 281k + 450k to 600k | CHARS |
| architecture | 55 to 133 + 150 to 215 | 100k to 278k + 290k to 363k | MAP (view), LIGHT (shadows) |
| dressing, tree trunks (one mesh for the whole map) | 1 + 2 | 38k + 75k | DRESS |
| dressing, unnamed meshes (wrecks, big props) | 4 to 18 + 19 to 30 | 10k to 55k + 52k to 120k | DRESS |
| dressing, sandbags | 2 to 6 + 6 to 12 | 6k to 18k + 18k to 36k | DRESS |
| props | 0 to 5 + 7 to 10 | 0 to 31k + 30k to 59k | DRESS / MAP |
| dressing, wall lamps | 8 to 44 + 0 | 2k to 8k | DRESS |
| dressing, signs | 12 to 36 + 0 | under 1k | DRESS |
| camp lights (stands) | 18 to 36 + 28 to 35 | 1k + 1k | LIGHT |
| interface | 122 | | UI |
| far world | 2 + 0 | 15k | LIGHT |

## Round four: integ 45c047f, Ribeira, ten players, 1600x900

Full tables: [perf/high.md](perf/high.md), [perf/low.md](perf/low.md).

### Cost, worst view (08_praca on both levels)

| level | frame draws | frame triangles | view | shadows | weapon view | interface draws | draws target | triangles target |
|---|---:|---:|---:|---:|---:|---:|---|---|
| High | 489 | 682,515 | 298 / 370,030 | 136 / 96,422 | 15 / 215,427 | 40 | 1,200: met | 600k: missed by 83k |
| Low | 345 | 606,593 | 282 / 377,988 | 15 / 12,568 | 15 / 215,427 | 33 | 500: met | 250k: missed, 2.4 times over |

Since the round-two table the High frame went from 2.12M to 0.68M triangles and Low from 1.49M to 0.61M. What is left, in
the worst view, each owner drawn alone (so the rows overlap a little):

| owner | High, view + shadow triangles | Low, view + shadow triangles | whose |
|---|---:|---:|---|
| first-person weapon and arms | 215k + 0 | 215k + 0 | ARMS |
| architecture | 225k + 13k | 225k + 7k | MAP |
| nine bodies | 45k + about 50k | 41k + 13k | CHARS |
| all dressing together | about 45k | about 40k | DRESS |
| far world | 15k | 15k | LIGHT |
| combat effects | 11k | 11k | CHARS |

The weapon view is the same 215k on every level and in every view: on Low it is 35% of the frame and on its own nearly
the whole 250k target. Architecture is the other half. Low cannot meet 250k until both come down; nothing of LIGHT's is
left to cut (shadows on Low are 12k).

### Frame rate

One run per level, six places, about four seconds each. The machine was not quiet (five other Godot processes, load
6 to 8), so Medium and Ultra were left out as agreed and these numbers are a floor, not the game's speed.

| level | load | lowest | average | GPU time per frame | where the lowest was |
|---|---:|---:|---:|---:|---|
| Low | 6.2 | 42 fps | 71 fps | 0.6 to 0.9 ms | 08_praca |
| High | 8.3 | 23 fps | 45 fps | 2.2 to 3.9 ms | 08_praca |

The GPU is not the limit on either level: under 1 ms on Low, under 4 ms on High. The slow frames are CPU time in the
game's own process step (script and physics; single frames of 60 to 330 ms in `process_ms`) while other jobs held the
cores. The same square on High, measured a minute later in the effects bench with nothing thrown, ran at 13.8 ms
(72 fps) with the same 3.2 ms of GPU.

### Smokes and scorestreaks (High, standing on the square, load 6.0)

`--fx-bench` throws the effects through FXManager where the camera stands and samples the frame.

| moment | average frame | worst frame | GPU | draws | triangles |
|---|---:|---:|---:|---:|---:|
| nothing thrown | 13.8 ms | 18.1 ms | 3.2 ms | 452 | 653k |
| smoke, first second | 26.2 ms | 84.2 ms | 6.5 ms | 458 | 663k |
| inside one smoke, settled | 20.6 ms | 37.1 ms | 4.3 ms | 463 | 662k |
| inside three smokes | 39.6 ms | 62.5 ms | 22.1 ms | 456 | 663k |
| kite deploy, first second | 14.7 ms | 57.7 ms | 3.2 ms | 454 | 655k |
| kite, next three seconds | 13.8 ms | 25.2 ms | 3.2 ms | 459 | 661k |
| stoop deploy, first second | 13.8 ms | 24.7 ms | 3.3 ms | 469 | 656k |
| eyrie deploy, first second | 13.7 ms | 14.6 ms | 3.2 ms | 489 | 660k |

- Smoke is fill, not geometry: draws and triangles do not move, GPU time does. One smoke adds about 1 ms, three
  overlapping add 19 ms (seven times the whole frame's GPU cost). The cost is the screen area the stacked transparent
  puffs cover when the camera is inside them: fewer and larger puffs near the eye, a cap on layers over one pixel, or
  drawing the smoke at half resolution would each cut it.
- The first frame of a smoke is a single hitch of 84 ms on the CPU side (process time 83 ms), not on the GPU: setting
  the effect up (nodes, materials, first use of its shader), not drawing it.
- A scorestreak deploy costs nothing while it runs. The kite's first frame is one hitch of 58 ms (process time); the
  stoop 25 ms; the eyrie none. Building the effect ahead of time (at round start, hidden) would remove both hitches.
- The bench calls the effects only: what MatchManager does for a streak (scans, bot reactions) is not in these numbers.

### After the smoke rework (c3994fb, merged head, High, one run, load about 6 falling to 4)

| moment | average frame | worst frame | GPU |
|---|---:|---:|---:|
| smoke, first second | 26.2 to 19.1 ms | 84.2 to 40.6 ms | 6.5 to 3.3 ms |
| inside one smoke | 20.6 to 21.2 ms | 37.1 to 46.8 ms | 4.3 to 3.2 ms |
| inside three smokes | 39.6 to 21.4 ms | 62.5 to 71.6 ms | 22.1 to 3.3 ms |
| kite deploy, first second | 14.7 to 13.7 ms | 57.7 to 15.0 ms | 3.2 to 3.2 ms |
| stoop deploy, first second | 13.8 to 13.8 ms | 24.7 to 26.8 ms | 3.3 to 3.3 ms |
| eyrie deploy, first second | 13.7 to 49.5 ms | 14.6 to 138.3 ms | 3.2 to 3.8 ms |

- The GPU cost of smoke is gone: inside a cloud the puffs are hidden and one veil covers the screen. Standing just
  outside a cloud, where the puffs are drawn, was not measured.
- With smoke up the process step still runs at 30 to 50 ms at its worst (13.8 ms once the smokes are gone), so what is
  left is script time. The frame before any smoke was also uneven in this run (16.5 ms, worst 48.9), so part of it may be
  the busy machine.
- The eyrie got slower in this one run, also in the process step. Not repeated, so it may be the machine.

## Round five: where the CPU time goes (integ 2f01eb3 and later, Ribeira, ten players, 1600x900)

**The low frame rates of round four were the busy PC, not the game.** The same live match, the same build:

| level | load on the PC | average | 1% low | main thread works | waits for a core | blocked (GPU, screen) |
|---|---:|---:|---:|---:|---:|---:|
| High | 13 | 57 fps | 12 fps | 9.2 ms | 3.0 ms | 5.5 ms |
| High | 9.7, falling | 180 fps | 59 fps | 5.0 ms | 0.1 ms | 0.5 ms |
| Low | 6.0 | 205 fps | 58 fps | 4.1 ms | 0.1 ms | 0.7 ms |

The runs use the lowest priority on the PC, so other jobs hit them harder than they would hit a player. Work itself
also takes about twice as long when the other cores are full. Compare numbers only within one run.

### Each part switched off and on in one live match (`--cpu-ablate`, High, load about 13)

Main thread's own working time, median of alternating 1.5 s windows. The empty check row reads -0.05 ms.

| part | ms a frame | owner |
|---|---:|---|
| other players: bodies, animation, hit shapes (drawing them: 0) | 2.5 | CHARS |
| occlusion culling | 1.2 | LIGHT, removed |
| sun shadows | 1.2 | LIGHT |
| local player and weapon rig, script | 1.2 | ARMS, GAME |
| match simulation: bots, bullets, movement | 1.1 | GAME |
| dressing, drawing | 0.8 | DRESS |
| effects | 0.5 | CHARS |
| first-person weapon view, drawing | 0.3 | ARMS |
| interface | 0.2 | UI |
| atmosphere script, architecture drawing, sound, physics server, dressing script | under 0.1 each | |
| all 3D drawing of the world together | 4.2 | |

On a calmer PC (load about 6) the same switches read about a third to a half of that.

- Occlusion culling cost more than it saved, on the CPU (0.4 to 1.2 ms) and on the GPU (0.4 ms), so it is off. Worst
  view without it: High 531 draws and 523k triangles (targets 1,200 and 600k: met), Low 416 draws and 313k triangles
  (500: met; 250k: missed by 63k).
- Sun shadows: no setting saves CPU time without changing the picture (one split instead of two saves 0.03 ms). Left.
- The weapon view reads 40k triangles since 2e2f4f9; the 215k in round four was measured on the build before it.
- One real freeze: 320 to 420 ms the first time a throwable is taken out, `WeaponView.collision_mesh` (ARMS).
- The host pays the match simulation; a client of a hosted game should not. That was not measured on a client.
