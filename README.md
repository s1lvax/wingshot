<p align="center">
  <img src="docs/media/banner.jpg" alt="WINGSHOT: Free source-available multiplayer sniper FPS" width="100%">
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Source--Available-ffae2e?style=flat-square" alt="Source-Available License"></a>
  <a href="https://godotengine.org"><img src="https://img.shields.io/badge/engine-Godot%204.8-478cbf?style=flat-square&logo=godot-engine&logoColor=white" alt="Godot 4.8"></a>
  <a href="https://wingshot.online"><img src="https://img.shields.io/badge/platforms-Windows%20%26%20Linux-2b3036?style=flat-square" alt="Windows and Linux"></a>
  <a href="CONTRIBUTING.md"><img src="https://img.shields.io/badge/PRs-welcome-38b6c9?style=flat-square" alt="PRs Welcome"></a>
</p>

<p align="center">
  <a href="https://wingshot.online"><strong>Play &amp; 3D Armory</strong></a> &middot;
  <a href="#gameplay">Gameplay</a> &middot;
  <a href="#arsenal">Arsenal</a> &middot;
  <a href="#arenas">Arenas</a> &middot;
  <a href="#run-from-source">Run From Source</a> &middot;
  <a href="#host-a-server">Host a Server</a> &middot;
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

---

Welcome to **WINGSHOT**, a free, source-available multiplayer sniper FPS built in **Godot 4**.

You play with bolt-action rifles, heavy snipers, crossbows, rail sidearms, and blades. Full-auto rifles do not exist here. Chain boost jumps, wall-runs, and high-speed slides across three compact arenas, then watch a slow-motion bullet camera follow the match-winning shot from scope to impact.

I am not a full-time game studio. This started as a hobby project to play with friends, and I made the source public so anyone can jump in, learn from the code, build maps or skins, host servers, report bugs, or send pull requests. **Everyone is welcome here.**

---

## Gameplay

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/media/exo-combat.gif" alt="Wall-run, quickscope, and slide gameplay" width="100%">
      <br><sub><strong>Exo-movement &amp; quickscopes</strong> &middot; Boost jumps, wall-runs, and slides</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/media/bulletcam.gif" alt="Slow-motion final kill bullet camera" width="100%">
      <br><sub><strong>Final kill bullet cam</strong> &middot; 4-act slow-motion tracking to impact</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/media/tactical-utility.gif" alt="Smoke grenade, molly, and bomb plant" width="100%">
      <br><sub><strong>Tactical utility</strong> &middot; Smokes, flashes, mollies, and bomb plants</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/media/butterfly.gif" alt="Butterfly Knife aerial flip and inspect" width="100%">
      <br><sub><strong>Butterfly Knife</strong> &middot; Unlocks at level 15 or 25 flying kills</sub>
    </td>
  </tr>
</table>

---

## What Is Inside

### Game Modes

| Mode | Players | Rules |
| :--- | :--- | :--- |
| **Search &amp; Destroy** | 5v5 | One life per round. Buy economy, smokes, flashes, mollies, bomb plant and defuse, halftime side swap, first to 7 rounds. |
| **Free For All** | 15 | Instant respawns with custom Loadout 1 to 5 switching, infinite reserve ammo, first player to 30 kills wins. |
| **One in the Chamber** | 15 | One bullet and three lives. Land a hit to earn another round, or pull your blade. |
| **Free Play** | Solo | Practice exo-movement, shots, and bots with no clock and all weapons unlocked. |

### Movement &amp; Gunplay

- **Full exo-movement:** Boost jump mid-air on a recharging thruster tank, wall-run along vertical surfaces, chain high-speed power slides, and mantle ledges.
- **No full-auto crutches:** Every weapon rewards precision shots, positioning, and timing.
- **Fluid third-person motion &amp; reworked bolts:** Smooth directional locomotion blends, grounded footsteps on stairs, and under-side sniper bolt cycles.
- **4-act final kill bullet cam:** Tracks the match-winning shot from the shooter's eyes, past the muzzle shockwave, alongside the spinning projectile with a live distance readout, into impact.
- **Animated medals &amp; audio:** Staggered medal pop-ins with rarity-matched shockwave rings, sparks, and metallic glints, paired with original foley and voice cues (`en` and `pt-PT`).

### Progression, Loadouts &amp; Skins

- **60 levels &amp; prestige:** Earn XP from kills, headshots, skill medals, and match finishes.
- **5 cross-mode Loadouts:** Customize Loadout 1 to Loadout 5 across modes with weapon unlock levels, 6 perks, and 3 attachments (**Extended Mag**, **Fast Mag**, **Laser**).
- **12 challenge skins &amp; Supply Cases:** Unlock camos through specific skills (aerial kills, wall-runs, slides, no-scopes, longshots, headshots) or open earned Field, Tactical, and Apex cases.
- **No cash shop:** Zero microtransactions and zero paid loot boxes.

---

## Arsenal

Every weapon demands aim. Damage numbers list body / head hits.

| Weapon | Slot | Class | Body / Head | Mag | Cycle | Notes |
| :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| **R700 Scout** | Primary | Sniper | 90 / 400 | 8 | 0.60 s | Fast bolt, agile handling, starter rifle |
| **WA-200** | Primary | Sniper | 55 / 200 | 10 | 0.40 s | Quick semi-auto precision rifle |
| **AWX-338** | Primary | Sniper | 105 / 400 | 8 | 1.00 s | Balanced one-shot bolt-action sniper |
| **M95 .50** | Primary | Sniper | 170 / 500 | 5 | 1.70 s | Heavy anti-materiel sniper, maximum power |
| **1894 Ranger** | Primary | Precision | 100 / 220 | 6 | 0.62 s | Lever-action rifle for mid-range aggression |
| **870 Slug** | Primary | Precision | 120 / 260 | 5 | 0.78 s | Single-slug pump shotgun |
| **TAC-15** | Primary | Precision | 115 / 350 | 1 | 0.20 s | Silent bolt precision crossbow |
| **R-357** | Secondary | Sidearm | 55 / 110 | 6 | 0.85 s | Heavy hand-cocked revolver |
| **DB-45** | Secondary | Sidearm | 58 / 115 | 2 | 0.32 s | Double-barrel pocket sidearm |
| **XM-9 Rail** | Secondary | Sidearm | 40 / 85 | 6 | 0.28 s | Chargeable rail sidearm |
| **Karambit** | Melee | Blade | 55 / 95 | - | 1.10 s | Fast curved blade |
| **Butterfly Knife** | Melee | Blade | 55 / 95 | - | 0.55 s | Folding blade (150 backstab, Lv 15 or 25 flying kills) |

---

## Arenas

Players vote on the next map in the lobby, and servers rotate arenas automatically after each match.

<table>
  <tr>
    <td width="50%" align="center">
      <img src="docs/media/map-ribeira.jpg" alt="Ribeira arena" width="100%">
      <br><strong>Ribeira (Sector 04)</strong>
      <br><sub>Cold riverside alleys, tram line, and rooftop flanks</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/media/map-aftermath.jpg" alt="Aftermath arena" width="100%">
      <br><strong>Aftermath (Sector 07)</strong>
      <br><sub>Weathered parking deck, burnt metro, and east ravine</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="docs/media/map-drydock.jpg" alt="Drydock arena" width="100%">
      <br><strong>Drydock (Sector 11)</strong>
      <br><sub>Container stacks, harbor crane, and upper catwalk</sub>
    </td>
    <td width="50%" align="center">
      <img src="docs/media/map-kasbah.jpg" alt="Kasbah arena" width="100%">
      <br><strong>Kasbah (Sector 14)</strong>
      <br><sub>Fortress courtyard, stone arches, and radar dish</sub>
    </td>
  </tr>
</table>

---

## Play

Download prebuilt alpha releases for Windows or Linux and inspect the 3D weapon viewer at **[wingshot.online](https://wingshot.online)**.

> **Windows note:** Alpha builds are unsigned right now. When SmartScreen appears, pick **More info**, then **Run anyway**.

### Run From Source

Install **Godot 4.8+**, clone the repository, and launch:

```bash
git clone https://github.com/s1lvax/wingshot.git
cd wingshot
./play.sh
```

---

## Host a Server

WINGSHOT supports online lobbies, LAN discovery, and headless dedicated servers with RPC rate limiting, input validation, and hot-reloaded IP banlists.

```bash
godot --headless --audio-driver Dummy --path . -- --server --lobby --port 7777
```

Players join on UDP port `7777` via **Play &rarr; Servers &rarr; Direct Connect**. Pass `WINGSHOT_BANLIST=/path/to/banlist.txt` to enable an IP banlist, and set `WINGSHOT_SERVER_KEY` if registering with a server directory (`tools/accounts/server.py` includes the optional account and directory server).

---

## Controls

Full controller support works across menus, loadouts, buy menus, killcams, and live matches.

| Action | Keyboard / Mouse | Controller |
| :--- | :--- | :--- |
| Move / Look | `WASD` / Mouse | Left Stick / Right Stick |
| Sprint | `Shift` | L3 |
| Jump / Exo Boost | `Space` (hold mid-air to boost) | `A` / Cross |
| Crouch / Slide | `Ctrl` or `C` | `B` / Circle |
| Fire / Scope | `LMB` / `RMB` | `RT` / `LT` |
| Reload / Interact | `R` / `E` | `X` / Square |
| Switch Weapons | `1` Primary, `2` Secondary, `3` Blade | `Y` / Triangle |
| Utility | `4` Flash, `5` Smoke, `6` Molly | D-Pad |
| Inspect / Buy / Loadouts | `F` / `B` | Back / View |
| Scoreboard / Pause | `Tab` / `Esc` | Start / Menu |

---

## Run Tests

Isolate `XDG_DATA_HOME` so tests leave your local saves and settings untouched:

```bash
export XDG_DATA_HOME=/tmp/wingshot-test-xdg
mkdir -p "$XDG_DATA_HOME"
bash tests/run.sh --only test_ui.gd
```

Run the full suite with `bash tests/run.sh`, or test the optional account server with `python3 tools/accounts/test_server.py`.

---

## Project Layout

```text
assets/     Models, PBR textures, maps, icons, fonts, and audio
scenes/     Godot scene entry points
scripts/    Gameplay, networking, chars, weapons, AI, world, and UI
shaders/    Custom shaders (scope, pulse, glass, case, skins, fog)
tests/      Headless gameplay, physics, UI, and network test suites
tools/      Account server, release packaging, Blender, and audio scripts
```

---

## Contributing

Bug reports, map edits, skin ideas, animation tweaks, audio improvements, docs, and first-time pull requests are welcome. Read **[CONTRIBUTING.md](CONTRIBUTING.md)** to get started, or open an issue on GitHub with steps to reproduce anything that breaks.

---

## License &amp; Credits

WINGSHOT is licensed under the **[WINGSHOT Source-Available License](LICENSE)**. It is free to read, build, play, host servers, mod for WINGSHOT, and contribute pull requests. First-party game assets are All Rights Reserved, and code or assets may not be copied into other games or redistributed commercially. Third-party CC0 models, textures, animation packs, and sound attributions live in **[assets/CREDITS-third-party.md](assets/CREDITS-third-party.md)**.
