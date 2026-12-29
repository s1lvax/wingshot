# Third-party assets

Everything here is CC0 (public domain dedication): no attribution is required, the list is kept so each file can be
traced. Models were downloaded as glTF with 1K textures, reduced and re-exported by `tools/dress/polyhaven_props.sh`.

| File in assets/models/props | Asset | Source | Licence |
| --- | --- | --- | --- |
| drum_a.glb | Barrel 01 | https://polyhaven.com/a/Barrel_01 | CC0 |
| drum_b.glb | Barrel 03 | https://polyhaven.com/a/barrel_03 | CC0 |
| cask.glb | Wine Barrel 01 | https://polyhaven.com/a/wine_barrel_01 | CC0 |
| barrier.glb | Concrete Road Barrier 02 | https://polyhaven.com/a/concrete_road_barrier_02 | CC0 |
| lamp_post.glb | Street Lamp 01 | https://polyhaven.com/a/street_lamp_01 | CC0 |
| lamp_wall.glb | Street Lamp 02 | https://polyhaven.com/a/street_lamp_02 | CC0 |
| bin.glb | Metal Trash Can | https://polyhaven.com/a/metal_trash_can | CC0 |
| radio.glb | Vintage Radio Transceiver | https://polyhaven.com/a/vintage_radio_transceiver | CC0 |
| suitcase_a.glb, suitcase_b.glb | Vintage Suitcase | https://polyhaven.com/a/vintage_suitcase | CC0 |
| tyre.glb | Old Tyre | https://polyhaven.com/a/old_tyre | CC0 |
| jerrycan.glb | Metal Jerrycan Green | https://polyhaven.com/a/metal_jerrycan_green | CC0 |
| trashbag.glb | Trashbag | https://polyhaven.com/a/trashbag | CC0 |
| fern.glb | Fern 02 | https://polyhaven.com/a/fern_02 | CC0 |
| Ivy leaves in the plant atlas (`assets/textures/dress/foliage.png`, source sheet `tools/dress/src/ivy_leaves.png`) | https://ambientcg.com/a/LeafSet017 | CC0 |
| Wooden crate (`crate.glb`) | https://polyhaven.com/a/wooden_crate_02 | CC0 |
| Barrel stove (`stove.glb`) | https://polyhaven.com/a/barrel_stove | CC0 |

## Body motion

Cut by `scripts/chars/tools/prep_glb.py takes`; which part of which take is used is listed in `scripts/chars/AvatarAnims.gd`.

| Files in assets/models/characters | Source | Licence |
| --- | --- | --- |
| moves_ual1.glb | Universal Animation Library (Standard), Quaternius, https://quaternius.com/packs/universalanimationlibrary.html | CC0 |
| moves_ual2.glb | Universal Animation Library 2 (Standard), Quaternius, https://quaternius.com/packs/universalanimationlibrary2.html | CC0 |

`moves_tripo.glb`, `fall_forward.glb`, `fall_side.glb` and `fall_limp.glb` are not third-party: they were made for the game (`tools/tripo-ledger.md`).

## Sound recordings

Cut, layered and levelled by `tools/audio/real_sounds.sh` and, for the newer weapons, `tools/audio/weapon_takes.py` (they download the
sources and rebuild every file).

| Files in assets/audio/sfx | Recording | Source | Licence |
| --- | --- | --- | --- |
| pigeons_flush, pigeon_flap, pigeons_settle | Flight of a pigeon (0476, 0840), Pigeons fighting (0841), Flight bird 1 to 4 (2891 to 2894), Joseph Sardin | https://bigsoundbank.com/flight-of-a-pigeon-s0476.html and the same site by number | CC0 |
| pigeon_coo | Dove cooing, mary905 (pdsounds.org) | https://commons.wikimedia.org/wiki/File:Dove_cooing.ogg | Public domain |
| wallrun_start, wallrun_loop, wallrun_stop | Power window raised / rolled down (3511, 3512), Electric car window opening 1 (1502), Knife blade scraped on a stone 1 to 3 (0327 to 0329), Joseph Sardin | https://bigsoundbank.com/power-window-raised-s3511.html and the same site by number | CC0 |
| gun_acor, gun_brecha, gun_estalo, gun_rail (the close shots and the distant ones of the first three; generated takes are mixed in) | The Free Firearm Sound Library: Model 12, Mossberg, Marlin 336, Model 1894, Charles Daly, Smith & Wesson 642, Savage 10 .300 Blackout; Ben Jaszczak, Brian Nelson, Kevin Heras, Matthew Nanney | https://opengameart.org/content/the-free-firearm-sound-library | CC0 |
| brecha_pump, and the weight under brecha_shell, estalo_open, estalo_close, virote_crank, fagulha_cell_in | Gun reload sounds, SpringySpringo | https://opengameart.org/content/gun-reload-sounds | CC0 |
| gun_virote, bolt_stick | Archery (0549), An arrow on a target (0548), Joseph Sardin | https://bigsoundbank.com/archery-s0549.html, https://bigsoundbank.com/an-arrow-on-a-target-s0548.html | CC0 |
| brecha_shell, acor_shell, acor_lever, estalo_load, estalo_open, virote_crank, virote_bolt, fagulha_cell_out, fagulha_cell_in, rail_vent | Pistol cocking 2 and 3 (1985, 1986), Gun loading 1 and 2 (1988, 1989), Pistol cocking hammer 1 and 2 (1992, 1993), Large ratchet (0795), Bullet case 9 mm on concrete 1 (1355), Electric strike 1 (3442), Pneumatic brake released (1490), Pneumatic cylinder small 1 (1491), Joseph Sardin | https://bigsoundbank.com/pistol-cocking-2-s1985.html and the same site by number | CC0 |
| exo_kick, exo_jet_loop | Pneumatic brake released (1490), Pneumatic cylinder small 1 to 3 (1491 to 1493), Air leak (1486), Blowtorch (0930), Joseph Sardin | https://bigsoundbank.com/pneumatic-brake-released-s1490.html and the same site by number | CC0 |

The other gun recordings (`gun_<weapon>_NN.mp3`, `gun_<weapon>_far_01.mp3`), the Fagulha's tap and coils (`coil_charge`) and the generated
takes under the rows above are not third-party: they were generated for the game by `tools/audio/gen_shots.mjs` and mastered by
`tools/audio/shot_master.py`.

## Trailer music

Written and mixed by `tools/trailer/music.py`; `tools/trailer/fetch_samples.py` downloads the recordings it plays. None of them ship
with the game. The Portuguese guitar, bass, lead and risers are made in the script, the rifle sounds are the game's own.

| Used for | Library | Source | Licence |
| --- | --- | --- | --- |
| Strings, brass, timpani, giant drums | VSCO 2 Community Edition, Versilian Studios | https://github.com/sgossner/VSCO-2-CE | CC0 |
| Drum kit, frame drums, cymbals, gongs, chimes | Versilian Community Sample Library, Versilian Studios | https://github.com/sgossner/VCSL | CC0 |

## Typefaces

SIL Open Font License 1.1; the licence text of each lies beside it in `assets/ui/fonts`.

| File in assets/ui/fonts | Typeface | Source |
| --- | --- | --- |
| archivo-latin-var.woff2 | Archivo | https://fonts.google.com/specimen/Archivo |
| bigshoulders-stencil-var.ttf | Big Shoulders Stencil | https://fonts.google.com/specimen/Big+Shoulders+Stencil |
| bigshoulders-var.ttf | Big Shoulders | https://fonts.google.com/specimen/Big+Shoulders |
| b612mono-regular.ttf | B612 Mono | https://fonts.google.com/specimen/B612+Mono |
