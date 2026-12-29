# LIGHT workstream report

Branch `ws/light` (on top of `ws/map` round one). Everything lives in `scripts/world/Atmosphere.gd`,
`shaders/atmo/*`, plus the test scene and measuring tools.

## What was built

- **Sky** (`shaders/atmo/sky.gdshader`): soft sun with a wide glow, two drifting cloud layers, haze toward the
  horizon, three far ridge lines with a dead-city skyline. Per map: Ribeira hazy morning (graded toward
  `owner/concepts/mood.png`), Freight overcast, Sandgate hard desert light.
- **Far world**: one mesh per map: the river valley, hills, about 600 far buildings with windows and gable roofs,
  a broken road bridge on the river (cranes for Freight, dunes for Sandgate), a river that mirrors the sky, birds.
- **Sun and shadow**: low warm sun from the river side, soft-edged shadows, small bias so feet and sills stay
  attached, cool readable shade.
- **Bounce light**: SDFGI chosen (see below) plus a light floor in every building you can enter, so nobody is a
  black shape in a black room.
- **Fog**: thin distance haze (a player at 40 m keeps about 90% contrast), dust inside buildings and a thicker
  column under each roof hole, dust motes that only show in sunlight.
- **Camp lights**: two tripod work lamps per bomb site (A warm halogen, B cold battery flood), shadow casting,
  the only artificial light on the map.
- **Final image** (`shaders/atmo/post.gdshader`): AgX tone curve, mild auto exposure, split-tone grade, greens,
  sharpening that backs off on silhouettes, light vignette, bloom only above a sunlit white wall. Drawn under the
  interface, so the scope and HUD are untouched. No TAA (ghosting on moving targets).
- **Wet ground**: `shaders/atmo/wet.gdshaderinc` (puddles that mirror the sky), driven by a per-map wetness value.
  Shown in the test scene; the map's own surface shader does not include it yet.
- **Quality levels** low / medium / high / ultra, render scale with FSR, first-run auto-pick, Compatibility support.

## Settings for the UI workstream (all on `GameConfig`)

- `graphics_quality`: `"low" | "medium" | "high" | "ultra"` (list: `Atmosphere.QUALITY_LEVELS`)
- `render_scale`: 0.5 .. 1.0 slider. When the player picks a level, set it to `Atmosphere.preset_render_scale(level)`.
- `detail_density`: 0 .. 1, read-only for others (DRESS, FX): how much grass, litter and particles to place.
- After changing any of them: `GameConfig.save_settings()` (emits `settings_changed`; applied live).
- First run with no saved quality: `Atmosphere.auto_pick()` chooses from the graphics card.
- For VIEW: `Atmosphere.viewmodel_environment()` (cheap environment for the weapon camera), `Atmosphere.current.sun_dir`.

## Bounce light: what was compared (Ribeira, same four interiors, `shots/light/gi-*`)

| Method | Result |
| --- | --- |
| SDFGI | Chosen for high and ultra. Real occlusion and warm bounce; about 0.5 ms GPU. Too dark alone in big closed rooms, hence the room light floor. |
| VoxelGI (baked at load) | Rejected: 10 s freeze on map load, light leaks through walls, flat. |
| LightmapGI | Not possible: the map is built at run time, baking needs the editor. |
| None (sky ambient + SSAO + room light floor) | Used on low and medium: flat but readable, free. |

## Measurements

**Not valid as final numbers**: the machine was busy the whole session (load 7 to 24, other workstreams rendering,
my jobs at lowest priority). GPU time is stable across runs and can be trusted; frame rates cannot. Re-run when quiet:
`tools/light-bench.sh wayland-N shots/light/bench/quiet` (prints the table, records load per run).

Ribeira, 1600x900, ten bots, six places, RX 7700 XT:

| Level | GPU ms avg / worst place | Frame rate seen (load) |
| --- | --- | --- |
| low (67% scale + FSR) | 0.70 / 0.96 | 81 to 202 fps (load ~7) |
| medium | 1.8 to 2.1 / 2.4 to 4.2 | 63 to 146 fps (load ~7), worse at load 24 |
| high | 2.4 to 2.5 / 3.0 | 86 to 165 fps with four shadow cascades (load ~7) |
| ultra | 4.6 / 5.6 | 28 to 105 fps (load ~7 to 21) |

Feature cost on high (GPU ms): SDFGI about 0.45, everything else inside the noise at this load.
The frame is limited by the CPU, not the graphics card: the first build submitted 6,000 to 11,000 draws a frame
(30 to 55 fps, `bench/before.json`); the merged map is at 2,000 to 5,000. Each sun-shadow cascade redraws the
casters, so high and medium now use two cascades (about 1,900 to 3,000 draws; 96 to 348 fps in the one run at
load ~7, `bench/merged-busy/splits_2.json`) and ultra keeps four. Whether high holds 120 everywhere is **unproven**
until the quiet re-run; Praça da Fonte and Rua de Trás are the two places to watch.

Compatibility renderer (`--rendering-method gl_compatibility`): starts and plays, `shots/light/compat`.
Missing there: fog volumes and shafts, SDFGI, SSAO, auto exposure, FSR upscaling, FXAA/SMAA (MSAA used instead).
One harmless start-up warning about screen-space AA from project.godot. Auto-pick gives it "low". No frame rate
measured on real integrated graphics: none on this machine.

## Screenshots (eye height, 1600x900)

- Before: `shots/light/before/` (sheet `_sheet.jpg`), numbers `shots/light/bench/before.json`
- After, high: `shots/light/after/`; low: `shots/light/after-low/`; Compatibility: `shots/light/compat/`
- Against the mood image: `shots/light/mood-vs-game.jpg`
- Test scene: `shots/light/lab/` (run: `SCENE=res://scenes/LightLab.tscn tools/light-run.sh wayland-N --lab-shots <dir>`)
- Freight and Sandgate: `shots/light/after-freight/`, `shots/light/after-sandgate/`

## Hooks in files I do not own

- `scripts/world/MapBuilder.gd`: `_build_apocalyptic_surroundings(...)` moved inside the `if atmosphere == null:` branch (one line).
- `scripts/game/Main.gd`: `if LightShots.maybe_run(self): return` before the other shot modes.
- `scripts/player/PlayerController.gd`: `vm_camera.environment = Atmosphere.viewmodel_environment()`.
- `scripts/game/GameConfig.gd`: `render_scale`, `detail_density`, first-run auto-pick, load and save of render scale.
- `project.godot`: `[shader_globals] ws_wetness`.
- Atmosphere switches off sun shadows on small primitive meshes (shutters, sills) under the map root at load.

## Still weak

- Frame rate not verified on a quiet machine; low level never run on integrated graphics.
- Sun shafts are subtle; dust motes are not clearly visible in any screenshot.
- Brighter and creamier than before but still a step darker and greyer than the mood image.
- One window on the Escadaria still catches a hard sun glint.
- The far city is simple: fine behind real buildings, poor when seen close (visible in the test scene).
- In the test scene a pale-clad player on a wall against the pale far city at 40 m is low contrast.
- Freight and Sandgate are tuned only roughly, on prototype geometry.
- The weapon is not lit by where the player stands (sun or shade): VIEW's rig, with the environment offered above.
- Camp tripods are placed from the site box corners and may land inside a prop once DRESS merges.
- Wet ground exists as an include only; MAP's surface shader has to call it.

## With another day

Quiet-machine numbers and a fix for whichever place misses 120; shafts tuned on the real market roof and arcade
after DRESS merges; weapon lighting that follows sun and shade; puddles wired into the map shader; proper Freight
and Sandgate passes; a real integrated-graphics test of low.
