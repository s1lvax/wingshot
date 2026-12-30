# GAME API: what the match exposes

For the UI, CHARS, ARMS and effects workstreams. Everything here is read-only for you unless it says otherwise.
Names in this file do not change. Levels, classes, skins, the lobby and accounts are in `CONTRACT-wave2.md`. Source: `scripts/game/MatchManager.gd` (autoload `MatchManager`),
`scripts/net/NetManager.gd` (autoload `NetManager`), `scripts/player/PlayerController.gd`.

## How the game runs now (one paragraph)

The match is a simulation in plain numbers, 60 steps a second, on the map file's boxes. It moves every player
(person, bot, someone on the network) with the same code, fires every shot and decides every hit. Scene nodes only
show it: `PlayerController` is the local camera and weapon view, `BotController` is every other player's body. On a
host or offline, `MatchManager.authority` is true and it decides. On a client it is false: the client predicts its
own player and shows what the host sends. **Every signal below fires the same way in all three cases**, so the
interface and the effects never need to know which one they are in.

## Signals (`MatchManager`)

| signal | when |
| --- | --- |
| `state_changed` | something slow changed (scores, money, roster, phase). Redraw the HUD. |
| `match_started(mode, map_id)` | a match begins here (also when a client joins one). `mode` is `snd` or `ffa`. |
| `round_started(round_num)` | new round; free for all fires it once with 1. |
| `phase_changed(phase)` | `lobby`, `buy`, `live`, `bomb_planted`, `round_end`, `match_end`. Every mode goes through `round_end` before `match_end`. On a client `last_round_winner` and `last_round_reason` arrive a moment later: use `outro_step`. |
| `outro_step(step, seconds, info)` | a round or a match is going out: see "How a round or a match goes out" |
| `announcement(title, subtitle, accent)` | big centre-screen text: "ROUND 3", "BOMB PLANTED AT A", "HALF-TIME". The round result is not one of them (`outro_step`). `accent` is a colour as `#rrggbb` or empty. |
| `kill_logged(entry)` | `entry`: `killer_id, killer, killer_team, victim_id, victim, victim_team, weapon_id, weapon, headshot, tags, distance, killer_pos, medals`. `medals` are the ids that `medal_earned` says right after. `tags` holds any of `HEADSHOT WALLBANG QUICKSCOPE NOSCOPE MELEE WALLRUN MIDAIR SLIDE`. |
| `bomb_state_changed(state, pos, site, time_left)` | `carried`, `dropped`, `planted`, `defused`, `exploded` |
| `match_ended(winner, summary)` | after the last scoreboard. `winner` is `attack`, `defense`, or the winner's name in free for all. `summary` = `get_ranked_scoreboard()`. |
| `spawned(id)` | a player was placed (round start, respawn). |
| `shot_fired(shooter_id, weapon_id, from, to, info)` | every shot, the knife too. `info`: `walls` (array of `{enter, exit, look}` for each wall gone through), `stop_look`, `stop_normal` (what it stopped in), `hit_id`, `zone`, `headshot`, `speed` (m/s, 0 = lands at once), `charge` (a rail shot: 1, or 0.75 on the last cell; 0 = any other), `silent`. A heavy knife cut has `heavy` true, and `behind` true when it came from behind. |
| `heavy_started(id)` | the knife's right click: the arm goes back. `shot_fired` with `info.heavy` follows 0.35 s later, when the blade lands, or never (another weapon, a throwable, the bomb or death calls it off). |
| `bolt_stuck(shooter_id, pos, dir, normal, look)` | a crossbow's bolt is in a wall, a floor or a prop and stays there. `dir` is the way it flew. Comes with its `bullet_landed`, on every machine. |
| `player_hit(victim_id, attacker_id, amount, zone, dir, killed, weapon_id)` | every hit. `zone`: `head`, `body`, `leg`. `dir` is the way the shot travelled. `weapon_id` may be `molly` or `bomb`. |
| `hit_confirmed(target_id, damage, killed, style)` | **local player only**: your shot landed. `style`: `headshot, wallbang, noscope, quickscope, melee`, and for a heavy knife cut `heavy` and `behind`. |
| `money_changed(id, amount, reason)` | **local player only**: "+$300 Kill, Velox". |
| `buy_result(ok, item, msg)` | **local player only**: the answer to `try_buy`. |
| `grenade_thrown(grenade_id, type, owner_id, pos)` | `flash`, `smoke`, `molly` |
| `grenade_bounced(grenade_id, pos, speed)` | every bounce, with the speed it hit at |
| `explosion(type, pos, radius)` | `flash`, `smoke` (the cloud opens), `molly` (the bottle breaks and lights), `molly_fizzle` (it broke in smoke: no fire), `bomb` |
| `fire_updated(grenade_id, cells, seconds_left)` | a molly's fire changed: `cells` is every patch of ground burning now (PackedVector3Array, each about 0.95 m radius), empty when it is out. Fires on lighting, on each spread and when smoke puts part of it out. |
| `streak_used(id, streak)` | `kite`, `stoop`, `eyrie` |
| `player_joined(id)`, `player_left(id)` | people coming and going, mid-match too |
| `local_player_died(killer_name, weapon_name, distance_m, killer_pos, tags)` | kept from the first build |
| `killcam_in(seconds, kill)` | **local player only**: you have just died; your killcam starts in 1.5 s, or 0 = there will be none (the bomb, your own fire). `kill` is the `kill_logged` entry. If your death ends the round, `outro_step` follows at once and there is no killcam of your own. |
| `local_player_respawn_requested` | kept from the first build: the local player is alive again |

## State you can read any time (`MatchManager`)

`active`, `mode`, `map_id`, `phase`, `phase_timer` (seconds left of the phase), `outro` (`{step, t, seconds, info}`), `round_number`, `score_attack`,
`score_defense`, `last_round_winner`, `last_round_reason`, `match_winner`, `local_id`, `authority`, `config`
(`rounds_to_win`, `buy_time`, `round_time`, `bomb_fuse`, `ffa_kills`, `ffa_players`, `bot_difficulty` ...),
`kill_feed` (newest first, six entries), `attack_target_site`.

`bomb`: `{status, pos, carrier_id, site, fuse, fuse_total, defuse_progress, defuser_id}`. The first build's
`bomb_state`, `bomb_position`, `bomb_carrier_id`, `bomb_site_name`, `bomb_timer` still read the same things.

`grenades`: array of `{id, type, owner, pos, active, radius}`. A smoke has `active = true` and a growing `radius`;
a lit molly has `active = true`.

`fires`: Dictionary grenade id -> `{cells, remaining}`: the ground burning right now, the same on host and client.
`in_fire(feet_pos) -> bool` answers for one point.

`intel`: `intel["attack"]["kite"]` is the seconds of Kite the attackers have left; same for `eyrie` and `defense`.
`intel_active("kite")` / `intel_active("eyrie")` answer for the local player's side.

### `combatants`: Dictionary id -> Dictionary, one per player

| key | meaning |
| --- | --- |
| `id`, `name`, `team` (`attack`, `defense`, `ffa`), `is_bot`, `skin`, `finishes` | who. `skin` is the operator picked for the side the player is on now (free for all: the attack one), `""` for a bot = the side's own. `finishes` is weapon id -> `gilt` or `ember`; a weapon that is not in it is Carbon. Both come from `GameConfig.look()` of the player's machine when they join and when they change (`NetManager.tell_look()`), and only what exists is taken; another operator is put on with the next round or life |
| `alive`, `hp`, `kills`, `deaths`, `assists`, `money` | score card |
| `kill_streak`, `best_streak` | kills in this life (a survived round does not end it, the change of sides does), and in the best life of the match |
| `pos` (feet), `vel`, `yaw`, `pitch` | where, at the last simulation step. **For drawing use `get_view_pos(id)`** |
| `move_state` | `grounded`, `airborne`, `sliding`, `wallrun_left`, `wallrun_right` |
| `crouching`, `sprinting`, `thrusting`, `mantling`, `wall_normal`, `boost` (0 to 100) | movement |
| `primary_weapon`, `secondary_weapon` (`""` = that slot is empty), `active_slot` (`primary` / `secondary` / `melee`), `ammo`, `reserve`, `reloading`, `reload_progress`, `reload_stage`, `charge` (0 to 1), `ads`, `ads_progress` | weapon: see "The arsenal" |
| `has_bomb`, `planting` (0 to 1), `defusing` (0 to 1), `has_defuse_kit`, `mollies`, `flashes`, `smokes` | objective and kit |
| `streak_score`, `streaks` (earned, unused), `ready_streak`, `active_streak`, `overdrive` (seconds of Stoop left) | streaks |
| `flash_blind` (0 to 1), `spawn_shield` (seconds), `respawn_timer` | status |
| `node` | the scene node showing this player (`PlayerController` or `BotController`), may be null |
| `weapon` | the best gun carried: the rifle, or the sidearm when there is none |

Ids: the host's own player and the offline player are `p1`; a network player is `p<peer id>`; bots are `bot_<n>`.
On a client the money and `reload_progress` of other players are not exact; `ammo`, `reserve` (of the gun held last) and
`reload_stage` are.

## Getters and calls (`MatchManager`)

```gdscript
local_combatant() -> Dictionary
get_ranked_scoreboard() -> Array      # rows: id, name, team, alive, kills, kill_streak, best_streak, deaths, assists, money, is_bot, weapon, weapon_id
get_alive_counts() -> Dictionary      # {"attack": n, "defense": n}
are_enemies(id_a, id_b) -> bool
get_view_pos(id) -> Vector3           # where to draw a player this frame (smooth at any frame rate, on host and client)
get_body(id) -> MoveBody              # the raw movement state (land_impact, land_age, boost ...)
get_active_weapon(c) -> String        # the weapon out of its holster: a rifle, a sidearm or a blade
rounds(c, slot) -> Array              # [magazine, reserve] of the gun in "primary" or "secondary", in the hand or not
smoke_blocks(from, to) -> bool
team_ids(team) -> Array[String]
tick_fraction() -> float

start_match(mode, map_id, opts := {})     # offline or host. opts overrides `config`, e.g. {"bot_difficulty": "hard"}
stop_match()
try_buy(id, item_id) -> Dictionary        # {ok, msg}; on a client the real answer comes by `buy_result`. A blade costs nothing, but has to be unlocked
skip_local_killcam()                      # free for all: respawn now
activate_streak(id) -> String
place(id, pos); give_weapon(id, weapon)   # screenshot tools and tests only (host/offline)
```

## Free Play (mode id `freeplay`, offline only)

The map to yourself, to try everything: no clock, no score, nothing ever ends (`round_end` and `match_end` never
fire; `phase` stays `live`, or `bomb_planted` while a bomb ticks).

- **Start it**: `ui.deploy_requested("freeplay", map_id)` as for the other modes (Main passes it to
  `MatchManager.start_match("freeplay", map_id, opts)`). UI: a third mode card, "FREE PLAY".
- **Bots** (the card's options, UI's names): `MatchManager.config["freeplay_bots"]` is `"none"` (default),
  `"targets"` (stand still), `"moving"` (walk the map, never shoot) or `"fighting"`; `config["freeplay_bot_count"]`
  is 0 to 9. Set them before starting, or call `MatchManager.set_freeplay_bots(behaviour, count)` during play.
  Bots are the other side (`team` `defense`), the player is `attack`.
- **Money**: never drops. The HUD state carries `unlimited_money: true` and `mode: "freeplay"`: show no price, or "FREE".
- **Armory**: `B` opens it anywhere, any time (Main already allows it). `try_buy` never refuses for money or phase;
  buying a throwable fills it to its limit, buying the held rifle refills its ammunition, a blade is in the hand at once,
  anyone can take the defuse kit.
  Three more items exist here only: `streak_kite`, `streak_stoop`, `streak_eyrie` (puts that streak in hand).
- **Dying**: back in 1.2 s with the same kit, where you fell (`config["freeplay_respawn"] = "here"`, default) or at
  the spawn (`"spawn"`). `MatchManager.freeplay_reset(id, "here" | "spawn")` does it at once, alive or dead (a
  "reset" button or key).
- **Bomb**: the player always carries it. Plant on a site, then let it blow, or let go of the key and hold it again
  to defuse. Either way it is back in hand a moment later. `can_plant` / `can_defuse` in the HUD state work as usual.
- Command line: `-- --freeplay`.

## Network (`NetManager`)

```gdscript
host_game(port := 7777) -> bool     # then start_match(...) as usual
join_game(address, port := 7777) -> bool   # the match arrives by itself; MatchManager.match_started fires
close_network()
signal connection_status_changed(text)   signal peer_list_changed   signal joined_host
signal connection_lost(reason)            # host quit or unreachable: Main returns to the menu
is_hosting, is_connected_client, connected_peers, get_local_lan_ip()
```

Dedicated server: `godot --headless --audio-driver Dummy --path . -- --server --port 7860 --mode snd` (see the top
of `scripts/game/Main.gd` for every flag).

## The local player (`PlayerController`, `Main.player`)

Signals kept: `hud_updated(state)`, `hit_confirmed(killed, headshot)`, `damage_taken(from_pos, amount)`.

`hud_updated` fires every frame. Keys: `hp, money, alive, team, weapon_id, weapon_name, ammo_mag, ammo_max,
ammo_reserve, reloading, reload_progress, reload_stage, charge, boost_ratio, boost_recharging, ads_progress, scoped, scope_type, mollies,
flashes, smokes, in_fire, has_kit, has_bomb, ready_streak, active_streak, streaks, streak_score, plant_progress,
defuse_progress, can_plant, can_defuse, wallrunning, sliding, speed, flash_blind, spectating, respawn_in`.

Fields kept: `head`, `camera`, `vm_camera`, `viewmodel`, `yaw`, `pitch`, `input_locked`, `primary_weapon`, `secondary_weapon`,
`active_slot`, `ads_progress`, `in_killcam`, `set_viewmodel_active()`, `start_killcam()`, `add_trauma()`.
New: `spectating_id` (the team-mate being watched after death), `refresh_weapon_view()`.

### Weight: what ARMS and CHARS read

Every number that gives the body weight in the view is in `scripts/game/Feel.gd` (stride, head bob, landing dip,
lean, recoil kick, flinch, field of view, the slow after a heavy rifle shot). The numbers of the body itself
(acceleration, braking, landing, slide commit, thrusters, the exo meter) are the constants at the top of
`scripts/game/sim/MoveSim.gd`, because both ends of a network game must step them identically.

| name | where | meaning |
|---|---|---|
| `speed` (float, m/s over the ground), `grounded` (bool) | `PlayerController` | this frame |
| `jumped` | `PlayerController` signal | feet left the ground by a jump or thrust |
| `landed(impact)` | `PlayerController` signal | touchdown; `impact` is the fall speed in m/s (3 = a step, 8.5+ = heavy) |
| `stepped(left_foot)` | `PlayerController` signal | one footfall, at `Feel.stride(speed, crouching, on_wall)` metres apart |
| `inspect_started`, `inspect_cancelled`, `inspecting` | `PlayerController` | aiming, firing, reloading, sprinting, switching or throwing ends an inspect at once |
| `player_jumped(id)`, `player_landed(id, impact)`, `dry_fired(id)` | `MatchManager` signals | the same for every player (host and offline; not sent over the network) |
| `Feel.stride(speed, crouching, on_wall)` | static | metres per footstep, for foot timing in the third-person walk |

Exo meter: holds 1.45 full jumps (was 1), one jump still burns what it did (same heights and gaps), refill starts
0.4 s after touching the ground and takes about 2 s from empty. `boost_ratio` in the HUD keys is 0..1 as before.

### Sprint-out (for ARMS)

`WeaponDB.WEAPONS[id]["sprint_out"]` (s): after a sprint the weapon cannot fire for this long (0.16 + 0.10 x the
view's weight: Shrike 0.215, Velox 0.23, Pilum 0.245, Kairos 0.26, Tormenta 0.33, Karambit 0.12). A trigger pulled
in that time is kept and fires the moment the weapon is up. The view gets the match's own flag every frame:
`viewmodel.game_sprinting` (1, 0; -1 = not told), set before `update_viewmodel`.

### Hip crosshair

`WeaponDB.WEAPONS[id]["hip_crosshair"]` (bool), also in `hud_updated` as `hip_crosshair` for the held weapon.
Rifles of every kind: `false`, always. The three sidearms and the Karambit: `true`; the interface draws it small.

### Bots

`config["bot_difficulty"]`: `easy` (default), `medium`, `hard`, `elite` (the old hard). The numbers are the `SKILL`
table at the top of `scripts/ai/BotBrain.gd`; `tests/test_bots.gd` prints what each level does in a duel.

## Throwables: flash, smoke, molly. No frag.

The owner removed the frag grenade (a deliberate difference from the browser game). Throwables are utility only.

| | price | carry | behaviour |
| --- | --- | --- | --- |
| `flash` | $200 | 2 | goes off 1.35 s after the throw. Blinds by distance (16 m) and by how directly you face it; a wall blocks it. |
| `smoke` | $300 | 1 | opens 1.3 s after the throw, grows to 4.8 m, blocks sight for 15 s, puts out any fire it reaches. |
| `molly` | $400 | 1 | bounces off walls, breaks on the first floor it meets and lights. Fire creeps over the ground to about 3 m (13 patches), stopped by walls, drops and smoke. Burns 7 s. Damage only while you stand in it: 20 a second rising to 40 after a second inside, so about three seconds to kill. It never bursts. It burns enemies and the thrower, not the thrower's team. Thrown into smoke it fizzles. A kill pays $300 and shows as "Molly". |

What each workstream needs:

- **UI**: buy menu item id `molly` (`WeaponDB.ECONOMY["molly_cost"]`), `frag` is gone (`try_buy` refuses it).
  HUD keys `mollies` and `in_fire`.
  Kill feed entries can have `weapon_id == "molly"`. A "you are burning" edge or tint on `in_fire` would help.
  The throw key is still the input action `grenade_frag` in project.godot: rename it to `grenade_molly` when you
  next touch the bindings and tell GAME (one line in PlayerController).
- **CHARS / effects**: `fx.fire(grenade_id, cells, seconds_left)` is called on every `fire_updated` when it exists
  (empty `cells` = put it out). Until then Main draws a glowing patch per cell. `explosion("molly", pos, r)` is the
  bottle breaking, `explosion("molly_fizzle", ...)` is it dying in smoke. A burning player is any player with
  `MatchManager.in_fire(c["pos"])`.
- **ARMS**: a thrown-bottle model for `molly` if you make throwables; the first-person throw is `trigger_throw()` as
  for the others.
- **Sound** (finished, so for the lead to decide): nothing in the bank is named for the molly. Main asks for
  `grenade_molly` (bottle breaks) and would use a burning loop; without them the fire is silent.

## Hooks for CHARS (already wired, they switch on by themselves)

- `PlayerController` and `BotController` call `Avatar.create(self, id, skin, team, first_person)` as soon as
  `res://scripts/chars/Avatar.gd` exists, fill an `AvatarState` every frame and call `apply`. They call `fire`,
  `melee`, `throw_grenade`, `flinch(dir, zone)`, `die(dir, zone, weapon_id)` and `respawn` from the signals above.
  Without the Avatar a coloured capsule stands in.
- **Hit shapes**: on the host, the Avatar's `Area3D` hit shapes (layer 3, meta `hit_zone`) are measured every step
  and shots are judged against them, where they were when the shooter fired. `head` counts as head, `leg` as leg,
  everything else (`chest`, `stomach`, `arm`) as body: the browser game has three damage numbers. A dedicated server
  builds the same (unseen) characters and judges on the same shapes; the built-in figure of the same size
  (`scripts/game/sim/HitShapes.gd`, head joint 1.611 m) is only the fallback when there is no Avatar.
- **Effects**: Main calls `fx.shot`, `fx.impact`, `fx.exit_puff`, `fx.blood`, `fx.bomb_explode`, `fx.streak` when
  they exist and the old `spawn_tracer` / `spawn_impact` otherwise.
- **Grenades are the match's now** (they must be the same for everyone on the network): `FXManager.throw_grenade`
  is no longer called. When the effects have `grenade_model`, they show the grenade in the air themselves (Main's plain ball is only
  the fallback); on `explosion` Main calls `fx.grenade_explode(type, pos, radius)` for flash, smoke and molly, and
  `fx.fire(...)` for the burning ground. Someone who joins mid-round is sent the fires already burning.

## Collision: the boxes are the truth

Players, bullets and grenades collide with the boxes of `assets/maps/<id>.json` only, never with engine physics
bodies. A prop that should stop a player or a bullet must be a box in the map file (or be added with
`MatchManager.map.add_box(min, max, wall_runnable, id, look)` after the map loads). Collision shapes added to the
scene by hand are invisible to the game.

## The announcer (MAJOR) and subtitles: for UI

- English is the new voice, **MAJOR** (`assets/audio/announcer_major/en`, loudspeaker version). Portuguese has only
  the old recordings, so there the announcer is still **CONDOR** until MAJOR is recorded in Portuguese. The credit
  line for the English announcer changes from CONDOR to MAJOR.
- `AudioManager.announcer_spoke(event, speaker, text)` fires when a line actually starts, with the speaker's name
  and the exact words of the take that is playing. This is the right source for subtitles: the announcer now says
  lines the interface does not know about (`round_first`, `round_final`, `count_5`..`count_1`, `wingshot`, side
  wins) and picks between takes. `Hud.gd` and `GameUI.gd` still guess the event themselves; I only changed their
  five `"CONDOR"` calls to `AudioManager.announcer_name()` / `AudioManager.announcer_text(event)`.
- `GameConfig.announcer_dry` (bool, saved): the same voice without the loudspeaker effect. A toggle in Settings,
  Audio is all it needs.
- `AudioManager.fired` / `missing` and the `--sound-log` flag list every sound event asked for.

## How a round or a match goes out

The host sets the clock, every machine goes through the same steps at the same moments, in every mode:

| step | seconds | what happens |
|---|---|---|
| `blast` | 2.5 | only after the bomb went off: the explosion plays out |
| `fade` | 2.0 | your own view, you can still move and look; nothing hurts any more; the picture goes grey |
| `result` | 1.5 | full grey with the result. From here on nobody plays, and what is still in the air comes to nothing |
| `replay` | 5.5 | only when a kill ended it: the final killcam, real time, not skippable |
| `board` | 4.0 | the scoreboard |
| `""` | | over: the next buy phase starts, or `match_ended` and `match_end` |

`MatchManager.outro` is `{step, t, seconds, info}` (`t` of `seconds` gone), `outro_step(step, seconds, info)` fires on every
change, the numbers are `MatchManager.OUTRO_SEC`. `phase` is `round_end` for all of it. `info`: `winner` (`attack`, `defense`,
or a player id outside Search and Destroy), `winner_name`, `reason` (`elimination`, `defuse`, `explosion`, `time`, `kills`),
`score_attack`, `score_defense`, `match_over`, and the kill that ended it: `killer_id` (`""` = none), `killer`, `killer_team`,
`victim_id`, `victim`, `weapon_id`, `distance`, `medals` (a clutch included), `tags`. `config.replay = false` drops the `replay`
step for everybody. A machine that joined after the kill has the step without a playback.

## Watching through someone's eyes: spectating and the killcams

All of them are the same thing on screen: the camera sits in another player's eyes, their weapon is in the hands
(it aims, scopes, fires and reloads as theirs did) and the HUD shows their weapon and sights.

- **Spectating** (Search and Destroy, dead): a living team-mate in first person; any key goes to the next one.
- **Killcam** (every mode): 1.5 s on your own death, then the kill through the killer's eyes, from 4 s before the hit to
  1.5 s after it. Any key skips it, but not the walking keys, and nothing pressed in the first 0.8 s. Then the team-mate's
  eyes, or outside Search and Destroy the respawn. No killer (the bomb, your own fire): no killcam.
- **Final killcam**: the same for everybody, in the `replay` step above.
- Every machine with a screen records what it showed (everyone's place and pose and the throwables 30 times a second, the
  shots, hits and throws, for 9 s), so a killcam costs no network traffic and shows what that player actually saw. The
  match carries on underneath.

| name | where | meaning |
|---|---|---|
| `playback` | `MatchManager` | `{active, kind, watch_id, t, duration, speed, hit_t}` and the kill as in `outro.info`; `kind` is `killcam` or `final`; the hit lands at `hit_t` (4 s in; less if the killer had only just joined) |
| `playback_started(kind, watch_id)`, `playback_ended(kind)` | `MatchManager` signals | this machine only |
| `playback_event(sig, args)` | `MatchManager` signal | something of that moment happens again: `player_hit`, `throw_started`, `heavy_started`, `grenade_thrown`, `grenade_bounced`, `explosion`, `bullet_landed`, with the arguments of that signal. Shots come as `shot_fired` with `info.replay == true`: draw and play them, do not count them |
| `watched_id` | `MatchManager` | whose eyes the camera is behind now, `""` = the player's own |
| `shown(id)`, `shown_grenades()`, `shown_fires()`, `shown_bullets()` | `MatchManager` | a player, the throwables, the fires, the rounds in the air as the screen should show them: the recording during a playback, the match otherwise. `get_view_pos(id)` for the place, `live_view_pos(id)` for the place in the match whatever is on screen |
| `start_killcam()`, `start_playback(kind, watch_id, from, to, speed)`, `stop_playback()` | `MatchManager` | |
| `watching`, `watch_name`, `watch_hp`, `watch_kind` | `hud_updated` keys | id and name of the watched player, their health, and `spectate`, `killcam` or `final` (`""` in your own eyes). While watching, `weapon_id`, `ammo_mag`, `ammo_reserve`, `reloading`, `ads_progress`, `scoped`, `scope_type`, `hip_crosshair` and `boost_ratio` are the watched player's; `hp`, `money`, `alive` stay your own. `spectating` is kept as before |

Every player has a second body for playbacks, the local one too (`Ghost_<id>`, made one a frame at the start, resting
otherwise). The bodies of the match (`Actor_<id>`) are hidden meanwhile, except one that lay dead through all of it.

## The approved ideas: what each workstream reads

Everything here is decided by the host and reaches every client (state in the snapshot or roster, signals as events).
Numbers live in `WeaponDB` (`TRICK_BONUS`, `SCOPE`, `MASTERY`, `muzzle_speed`), `MatchManager.config` and
`MoveSim`. A row marked *stub* exists with its default and does nothing yet.

| idea | signals | state and calls | settings and numbers |
|---|---|---|---|
| 1 trick bonus | `kill_logged(entry)`: `entry.bonus` (int, the trick part, already inside the cash paid), `entry.score` (int, 100 plus the bonus outside S&D), tag `LONGSHOT` added | `combatants[id].score` (free for all, one in the chamber) | `WeaponDB.TRICK_BONUS`, `TRICK_BONUS_CAP` 250, `LONGSHOT_M` 60 |
| 2 final killcam | `outro_step("replay", ...)`, `playback_started("final", killer_id)` | "How a round or a match goes out" and "Watching through someone's eyes" above | `config.replay` (bool, default true) |
| 4 glint, breath | none | `combatants[id].glint` 0..1, `.scope_time` (s since full scope-in), `.breath` 0..1 air left, `.breath_state` `""`, `"holding"`, `"recovering"`; `MatchManager.glint_seen(viewer_id, id)` -> 0..1 (cone and walls checked); `MatchManager.scope_sway(id)` -> Vector2 (yaw, pitch in radians) already added to the camera and to the shot | `WeaponDB.SCOPE` (glint from 0.6 s to full at 2 s, seen within 25 degrees of the aim; steady until 1.5 s, then up to 0.4 degrees of figure-eight; breath 3 s, then 2 s at 1.5 degrees; x0.88 speed in a long-held scope); hold breath = sprint key while scoped |
| 5 map changes | `map_changed(what, on)` (`"fog"` or `"tide"`; `on = false` only when a new match clears it), plus `announcement` "FOG ON THE QUAY" / "TIDE IN" | `MatchManager.map_state` = `{fog: 0..1, tide: 0..1}`, the same on every machine (late joiners get it in the roster); `MatchManager.sight_at(eye)` -> metres (1000 = no limit); `fog_hides(eye_a, eye_b)`, which bots obey; `combatants[id].wet` (m of water at the feet); `map.water_depth(pos, tide)`; `map.tide_zones`, `map.fog_top` (4 m on Ribeira, 0 elsewhere). Main calls `Atmosphere.roll_river_fog`; DRESS draws the tide from `map_changed`; `AudioManager.wet_step(pos)` -> `Dressing.splash` | Fog: from half time in Search and Destroy, after `config.fog_after_sec` 300 in free for all, in over `fog_roll_sec` 60; `fog_sight_m` 75 when both pairs of eyes are below 4 m (LIGHT's measure: readable at 60 m, lost at 75). Tide: when a side is `tide_wins_left` 2 rounds from winning, or the leader `tide_kills_left` 6 kills from the end; in over 20 s. In water deeper than 5 cm: speed x0.85 falling to x0.6 at knee depth (0.45 m), no slide, `footstep_water` heard to 40 m even crouched |
| 6 bullet travel | `shot_fired` at the trigger pull as before, with `info.speed` (m/s, 0 = lands at once) and `info.gravity`; for a rifle `to` is where a straight shot would stop and `info.hit_id` is empty (not known yet). `bullet_landed(shooter_id, weapon_id, pos, info)` when it stops: `info.hit_id`, `zone`, `headshot`, `stop_look`, `stop_normal`, `walls`. `player_hit`, `hit_confirmed` and the kill come at that moment, not at the trigger pull | `MatchManager.shown_bullets()` (`{id, owner, weapon, pos, vel, from}`; a client flies them itself from `shot_fired`, for the eye only) | `WeaponDB.WEAPONS[id].muzzle_speed`: Tormenta 600, Pilum 760, Kairos 820, Velox 900 m/s; Shrike and Karambit 0. `BULLET_GRAVITY` 12.5: drop 0.11 m (Velox) to 0.25 m (Tormenta) at 120 m, under 5 cm at 50 m. `WeaponDB.bullet_drop(weapon_id, metres)`. A remote shooter's bullet is judged against where they saw each player, moved on by the bullet's flight time. Bots do not lead |
| 7 wallbang | `hit_confirmed(..., style)` with `style.wallbang`; `local_player_hit(info)` to the victim: `{attacker_id, amount, zone, headshot, wallbang, from}` | | |
| 8 scopes | | `GameConfig.reticles` (rifle id -> `mildot`, `cross`, `chevron`, `post`), `GameConfig.finishes` (weapon id -> finish) | chevron drop marks: `WeaponDB.bullet_drop(weapon_id, metres)` |
| 10 momentum | `PlayerController.chain_kept(kind, speed)`; `MatchManager.chain_kept(id, kind, speed)` (host and offline); kinds `slide_jump` (jump in the 0.15 s after the slide's 0.25 s commit: the air keeps the slide's speed), `wall_jump` (kick off within 0.25 s of taking the wall), `land_slide` (slide within 0.15 s of landing: costs 10 of the meter, not 15) | `PlayerController.speed_fx` 0..1 (0 at sprint speed, 1 at the 11.5 m/s cap): for the weapon tuck; wind sound `wind_loop` follows it | `MoveSim.CHAIN_WINDOW` 0.15, `CHAIN_WALL_WINDOW` 0.25, `CHAIN_SPEED_CAP` 9.5 m/s in the air (the thrusters cancel it, so boosted heights and gaps are unchanged), `CHAIN_SLIDE_COST` 10; `Feel.FOV_MOMENTUM` 7 degrees, `TURN_ROLL_DEG` 2.2; `GameConfig.reduce_motion` turns the view push and every lean off |
| 11 one in the chamber | `announcement` at the start and with the winner; `match_ended(winner_name, board)` | mode id `oitc` (in `MatchManager.MODES`; `MatchManager.is_ffa()` is true for it and for `ffa`; teams are `"ffa"`). `combatants[id].lives`, `.score`, `.ammo`; `phase_timer` is the match clock. Shrike with one bullet and no reserve, Karambit; a kill gives one bullet; nothing to buy, no grenades, no streaks | `config.oitc_lives` 3, `oitc_time` 300. Kill 100 score (tricks add as in free for all), knife kill double. Ends with one player holding a life, or on the clock: most kills, score settles a tie. Out of lives: you watch the others |
| 13 safe area | `announcement` ("THE ASH CLOSES IN") when it starts; a death outside is a `kill_logged` with `weapon_id` `"zone"`, weapon "Ash" | `MatchManager.safe_zone` = `{active, center, radius, start_radius, final_radius, closes_in}`, the same on host and clients every frame (sent once in the roster, then it runs on the clock); `MatchManager.in_safe_zone(pos, margin = 0)`. Free for all only. The centre is a random waypoint among the most central third; the circle starts around the whole map. Respawns are inside it; bots run in and stay in | `config.zone_after_sec` 480, `zone_close_sec` 180, `zone_final_radius` 12.5, `zone_dps` 8 (4 every half second) |
| 14 wind and smoke | `wind_changed(wind)` at every round start | `MatchManager.wind` (Vector3 over the ground, where it blows to, length 0.6 = m/s of drift); Main passes it on as `Atmosphere.set_wind(bearing, 1.0)`. A smoke's `pos` in `MatchManager.grenades` is the drifted cloud; sight (`smoke_blocks`) follows it | `WIND_SPEED` 0.6 m/s; the cloud's middle stays 1 m off walls and slides along them; `SMOKE_OPEN_THIN` 0.25: 12 s in the open, the full 15 s between walls or in still air |
| 15 dry growth | `zone_scorched(zone)` (index into `map.burn_zones`); `fire_updated` carries the extra cells | `map.burn_zones` (`{id, min, max}` from `assets/maps/<map>.dress.json`, key `burnZones`), `MatchManager.scorched` (indexes, cleared each round). DRESS draws it from the signal itself | a cell every 0.15 s across the patch (bare ground: two rings in 0.9 s), up to 40 cells, 3 s longer; a scorched patch burns like bare ground |
| 16 birds | `birds_flushed(perch, pos, by_id)`, `birds_returned(perch)` | `map.perches` (PackedVector3Array from the same file, key `birdPerches`), `MatchManager.birds` (perch -> seconds until back). DRESS lifts the flock from the signal itself; sound `birds_flush` at the perch | a sprint, a landing harder than 3 m/s or a gunshot within 10 m; back after 20 s; walking and crouch-walking do not disturb them |
| 17 last 30 s | | sound events `bell_toll` (30 s left in the round), `bell_toll_slow` (10 s), `bomb_siren` (bomb planted, last 10 s); the announcer's lines stay | |
| 19 mastery | | `MatchManager.profile.mastery` (weapon id -> kills, float). `profile` is `{}` until `load_profile(path)` is called: Main does it for real play only (not a server, not `--autoplay`, not headless) | `WeaponDB.MASTERY`, `BOT_KILL_SHARE` 1/3. Free play does not count |
| 20 career | | `MatchManager.profile`: `longest_shot_m`, `fastest_quickscope_s` (0 = none yet), `best_chain` (trick kills in a row in one life), `headshots`, `noscopes`, `wallbangs`, `kills`, `kills_by_weapon`, `matches` and `wins` (mode id -> count), `time_played_s` | saved in `user://wingshot_profile.cfg` at every match end and when a match is left |
| 22 headshot | `hit_confirmed` `style.headshot` | sound event `kill_headshot` | |

## Throwables

Its key (`grenade_flash`, `grenade_smoke`, `grenade_frag` = molly) brings the throwable into the hand: `combatants[id].nade`
is `"flash"`, `"smoke"`, `"molly"` or `""`, and `hud_updated` carries `throwable` and `throwable_count`. A **left click**
throws it, once, in full: `throw_started(id, type)` fires on every machine at the click and the throwable leaves
the hand `MatchManager.THROW_RELEASE_SEC` (0.20 s) later, when `grenade_thrown` fires and the count drops. The right
click does nothing while a throwable is in the hand (no aim, no throw). The same key or a weapon key puts it away
unspent. After the throw the weapon held before is back; the click that threw does not turn into a shot until the
button has come up. It is the same overhand throw at any look angle (19.5 m/s, smoke 16): looking down throws it down.
Fuses run from the moment it leaves the hand. Bots throw with their key alone, with the same 0.20 s.

`MatchManager.predict_throw(id, type)` is the flight it would have if it left the hand now, by the same sums and the same
steps: `points` (one a tick), `bounces` (`pos`, `normal`, and `at`, the point it comes before), `end_pos`, `end_normal`,
`airburst` and `radius`. `GrenadeArc` draws it for the local player while a throwable is in the hand, and hides at the click.

For ARMS: `ViewmodelRig` has three small hooks made by GAME: `hold_throw(type)` (the throw action held at 0.10 s, the
throwable shown in the hand), `release_throw(false)` (its flag means nothing any more; it runs on: the release frame at 0.30 s is 0.20 s later, which is
when the projectile appears) and `cancel_throw()`. Change the held pose freely; keep 0.20 s from release to the frame
the hand opens, or tell GAME the new number.

Safe area (idea 13): free for all only. Not in one in the chamber, Search and Destroy or free play.

## Movement, second round (G1, G6, G7)

- **A jump is a jump.** The press that leaves the ground, a ledge or a wall never burns fuel, however long it is held
  (1.15 m). The boost is the second press, in the air, held for as long as it should burn. Stepping off an edge and
  pressing once in the air is a boost too.
- **The tank holds two boosts.** `combatants[id].boost` is still 0 to 100; one full boost is 50
  (`100 / MoveSim.METER_JUMPS`), so the HUD can draw two cells. Refill on the ground is unchanged (0.4 s wait, empty to
  full in 2 s). A slide still costs 15.
- **A wall-run refuels**: `MoveSim.WALLRUN_REFUEL` 16.7 a second (a third of a boost) while on the wall, none in open air.
- **On foot is slower**: walk 4.9 m/s (was 5.4), sprint 6.85 (was 7.6). Exo speeds are unchanged: slide 10, wall-run 8.5,
  a kept chain up to 9.5, nothing over 11.5. Footsteps at a walk are quieter (8 dB under a sprint).

Measured: plain jump 1.15 m; standing boost jump 3.76 m (was 3.77); sprint and boost from take-off to touchdown 9.19 m
(was about 10.0); widest gap 9.52 m jumping 20 cm early, 10.20 m from the very edge, 11.24 m with perfect timing (were
10.04, 10.70, 11.32); an 8 m gap is still safe at every rifle weight. A plain sprint jump with no boost is about 10%
shorter than before (about 4.1 m of flight on the flat).


## Quick switch (G3)

Input action `quick_switch` (Q by default, made in `GameConfig._ready` so the key settings can rebind it): takes out
the last thing held, whether rifle, sidearm, knife or throwable (`select_slot = "last"` in the input), and Q again goes
back. Something that is gone (a thrown grenade, a rifle lost with a life) is skipped for the first other thing carried. A weapon taken out cannot fire for its `draw_block` (WeaponDB, seconds: Shrike 0.55, Pilum 0.50, Velox
0.45, Kairos 0.60, Tormenta 0.70, Karambit 0.25, the lengths of ARMS's draws); a click during the draw fires the moment
it is up. Swapping away and back does not skip a bolt: each weapon's cycle runs on in its holster, and the other one does
not wait for it.

## Pace and throwables (G2)

| | was | now |
|---|---|---|
| buy time (`MatchManager.BUY_TIME_SEC`, `config.buy_time`) | 12 s | 20 s |
| round time (`MatchManager.LIVE_TIME_SEC`, `config.round_time`) | 1:45 | 2:15 |
| carried, each kind (`WeaponDB.GRENADE_CAPS`) | flash 2, smoke 1, molly 1 | 2, 2, 2 |
| flash / smoke / molly (`WeaponDB.ECONOMY`) | 200 / 300 / 400 | 150 / 225 / 300 |

Bots buy two throwables with whatever money is there (attackers smoke and flash, defenders molly and smoke) and up to two of
each from what the next round does not need. They throw more than once a round, 3.5 s apart, working out the arc on the real
flight first (within 2 m of the spot meant, nothing thrown that cannot get there): attackers smoke the defenders' side of the
site and flash it, defenders shut a called way in with fire or smoke and flash the bomb before going for it, a hurt bot smokes
itself out of a fight. For DRESS: `_start_nade(type, target)` while `nade_type == ""`. Do not smoke the bomb itself: bots
never shoot into smoke, so the defuse becomes free (it took the defenders from 43 to 86 of 100 rounds).

## Medals and milestones (G5)

Host decides, everyone hears: `medal_earned(id: String, player: String)` and `milestone_reached(tier: int, player: String)`.
`player` is the combatant id; `tier` is the kills in ONE life (`MatchManager.MILESTONES`: 5 Fledgling, 10 Talon, 15 Raptor,
20 Stoop, 25 Apex, 30 Wingshot, and 31 Unstoppable for every kill after the thirtieth), so it can come again in the next life. The local player's are counted in `profile.medals` (`{id: count}`) and `profile.milestones`
(`{kills: count}`), never in freeplay.

| id (`MatchManager.MEDALS`) | given for |
|---|---|
| `one_shot` | a gun kill on someone at full health |
| `headshot`, `wallbang`, `noscope`, `quickscope` | the shot's style |
| `airborne` | shooter in the air (not on a wall) |
| `wallrun_kill` | shooter on a wall |
| `longshot` | gun kill over 60 m (`LONGSHOT_MEDAL_M`) |
| `through_smoke` | the bullet's line crossed smoke |
| `double`, `triple` | second and third kill, each within 4.5 s of the one before |
| `first_blood` | first kill of the round (of the match outside Search and Destroy) |
| `clutch` | Search and Destroy: left alone against two or more, and the round won. Comes at round end |

One kill can give several, sent in the order of `MEDALS`. Sound: a stinger on your milestone; MAJOR says "WINGSHOT!" at 30,
the only existing recording that names a tier. The other six tiers have no line until new ones are recorded.

## The rifles (G4)

Everyone has 100 hp. All of it is `WeaponDB.WEAPONS[id]`; the stats bars read the same keys.

| | Pilum (`merlin`) | Velox (`kestrel`) | Kairos (`peregrine`) | Tormenta (`harrier`) |
|---|---|---|---|---|
| what it is | light | semi-auto | all-rounder | heavy |
| `damage_head` / `damage_body` / `damage_leg` | 400 / 90 / 60 | 200 / 55 / 40 | 400 / 105 / 75 | 500 / 170 / 110 |
| kills with | head; body leaves 10 | head; two to the body | chest and up | anywhere |
| `ads_time` (s) | 0.20 | 0.30 | 0.38 | 0.55 |
| `move_speed_mult` | 1.02 | 0.98 | 0.94 | 0.82 |
| `ads_fov` (smaller = more zoom) | 38 | 34 | 28 | 18 |
| `wall_penetration` (m) | 0 | 0.2 | 0.5 | 1.6 |
| `cycle_time` (s between shots) | 0.60 | 0.40 | 1.00 | 1.70 |
| `semi_auto` (stays in the scope between shots) | | yes | | |
| `hitbox_pad` (m, how forgiving) | 0.03 | 0 | 0.03 | 0.09 |
| `muzzle_speed` (m/s) | 760 | 900 | 820 | 600 |
| cost, magazine, reload | 1000, 8, 2.0 s | 1500, 10, 2.4 s | 4750, 8, 2.2 s | 3300, 5, 3.6 s |

A wall shot through loses a fifth of its damage, so a Kairos chest shot through a wall leaves 16 hp. Shrike and Karambit
unchanged. No general health change.

## The arsenal: three slots, eleven weapons

| slot (key) | `category` | weapons |
|---|---|---|
| `primary` (1) | `sniper` | `merlin` Pilum, `kestrel` Velox, `harrier` Tormenta, `peregrine` Kairos |
| `primary` (1) | `precision` | `acor` Açor, `brecha` Brecha, `virote` Virote |
| `secondary` (2) | `sidearm` | `shrike` Shrike, `estalo` Estalo, `fagulha` Fagulha |
| `melee` (3) | `melee` | `knife` Karambit, `butterfly` Butterfly Knife (level 15 or 25 flying kills). The one worn is `c["melee"]`; swapped for nothing in the shop |

Everybody starts with the Shrike and an empty slot 1. A rifle never replaces the sidearm and the other way round; a death
costs both (back to the Shrike), surviving a round keeps both, full. A bought rifle comes into the hand; a sidearm bought
behind a rifle stays on the belt (in free play everything taken comes into the hand). Each gun keeps its own rounds. The key
of an empty slot does nothing. Free for all hands out the guns of the chosen class (the Kairos and the Shrike without
one), one in the chamber the Shrike.

| | Açor | Brecha | Virote | Estalo | Fagulha | Fagulha, charged |
|---|---|---|---|---|---|---|
| cost, kill reward | 1800, 350 | 2200, 350 | 2400, 300 | 400, 500 | 600, 450 | |
| `damage_head` / `body` / `leg` | 220 / 100 / 58 | 210 / 105 / 65 | 350 / 115 / 75 | 115 / 58 / 42 | 85 / 40 / 30 | 140 / 75 / 50 |
| `falloff` | body to 82, 12 to 28 m | head to 85, 18 to 32 m; body to 42 and leg to 28, 8 to 22 m | | | | |
| `cycle_time`, `ads_time` | 0.62, 0.18 | 0.96, 0.29 | 0.20, 0.24 | 0.32, 0.15 | 0.28, 0.17 | 0.65 |
| magazine, reserve | 6, 24 | 4, 16 | 1, 12 | 2, 16 | 6, 24 | takes 2 |
| reload (s) | 0.42 + 0.40 a round + 0.32 | 0.45 + 0.46 a round + 0.47 | 1.15, by itself | 1.55 | 2.1 | |
| `muzzle_speed`, `range_m` | 820, 160 | 520, 65 | 135, 150 | lands at once, 60 | lands at once, 110 | |
| `wall_penetration` | 0.15 | 0.22 | 0 | 0 | 0 | 0.35 |

- **Karambit**: left click is the quick slash (55 to the body, 0.50 s between two). Right click is the heavy cut,
  `WEAPONS["knife"]["heavy"]`: the blade lands 0.355 s after the click, 1.05 s between two, 95 / 85 / 65 (head, body, leg)
  from the front and 150 from behind (looking the way the other one faces, within 60 degrees). One for each press; a press
  during the draw or in full run counts; a right button still down from aiming does not. Bots only slash.
- **Numbers of a shot**: `WeaponDB.shot_spec(id, charge)` is the weapon's entry, with the `charged` ones in place for a rail
  shot; `WeaponDB.damage_at(spec, zone, metres)` is what a hit takes before walls. `WeaponDB.is_scoped(id)`: the four
  snipers only (glint, breath, sway, no-scope and quick-scope belong to them).
- **Fagulha**: the shot leaves when the trigger is let go. Held for less than 0.50 s it is the plain one; from there on the rail,
  which goes through 0.35 m of wall and kicks the aim of whoever it hits by the full 2.5 degrees. `combatants[id].charge` climbs from 0
  to 1 in 0.55 s and waits there, for every player on every machine. The reload key, a sprint, another weapon, a throwable or
  the bomb lets the charge go without a shot.
- **Rounds one by one** (Açor, Brecha): `reload_stage` is `start`, then `shell` for each round, then `end`; an empty Brecha begins
  with `port` (the first round straight into the chamber, 0.45 s; empty to full 2.30 s). `reload_progress` runs 0 to 1 within the
  stage. A trigger pull stops it as soon as there is a round to fire, and that shot leaves at once. A magazine is one
  stage, `""`.
- **Virote**: `info.silent`: no bot hears it, no bird lifts, no flash, no crack past the ear. Its bolt falls as
  `WeaponDB.bullet_drop("virote", metres)` says (0.5 m at 40 m) and stays where it lands for `stick_sec` (12 s).
- **Rounds in the air**: `MatchManager.shown_bullets()`, `{id, owner, weapon, pos, vel, from}`, now on a client too (it flies them
  itself until `bullet_landed`), and in a killcam.
- **View** (ARMS), each used if the weapon view has it: `viewmodel.charge` is set every frame; `viewmodel.reload_stage(stage, seconds)`
  comes as each stage begins and once as `("", 0.0)` when a reload by rounds is stopped before its end. A magazine, and the
  Virote's bolt, is `trigger_reload(reload_time)`, once.
- **Hands and moves of the Açor, the Brecha and the Virote**: `scripts/weapons/view/sets/{Acor,Brecha,Virote}.gd`, in the form
  `ViewClip.gd` describes. A stage plays `reload_<stage>`, or `reload_<stage>_dry` while the action is still open (after the
  last round) and for the stage that follows a `port`. Holds: `tools/blender/holds_primaries.py` is fitted by `fit_grip.py` into
  `assets/models/hands/holds_primaries.json`; `Grip.gd` reads every `holds*.json` in that folder.
- **Open sights**: `scope: "reflex"` (Açor, a ring and a dot) and `"reflex_range"` (Virote, a dot, bars for 20, 40, 60 and 80 m as
  wide as a pair of shoulders there) are drawn by `OpenSight.gd` in the window of the sight, on the point of aim whatever the
  hands do. No scope screen: `WeaponDB.is_scoped(id)` is false. The Brecha has a ghost ring and a post.
- **The Virote's string** is two parts, `part_string_l` and `part_string_r`, turned and stretched every frame from the cams to
  `part_carriage` (`ViewmodelRig._pull_string`; in other players' hands it stands still).
- **Effects** (CHARS): `fx.stick_bolt(pos, dir, normal, look)` is called for `bolt_stuck` when it exists; until then Main puts up a plain
  shaft (24 at most).
- **Borrowed until the real files are there**: `WeaponDB.STAND_IN` names the weapon whose models the Estalo and the Fagulha use while
  their `<id>_carbon.glb` is missing (`WeaponDB.model_of(id)`).
- **Sounds**: `shot_<id>` and `shot_<id>_far` (none far away for the Virote), `shot_fagulha_rail`, and with it `rail_vent` (the coils blowing
  off their heat 0.15 s later), `coil_charge` (a loop the game turns up and pitches 0.8 to 2.0 with the charge), `bolt_stick`. The game plays
  all of these, and the hands of the **others** within 22 m from the weapon's own fields: `sfx_bolt` so long after a shot (`bolt_at`: the
  lever, the pump), `sfx_reload` as a reload begins or with every round of a tube, `sfx_loaded` as it is done.
  The weapon in one's own hands plays its beats itself (ARMS). Recordings, with the seconds of what is heard in them:
  | | |
  |---|---|
  | `brecha_pump` 0.6 s, two takes | back 0.09, home 0.26 |
  | `brecha_shell` 0.26 s, two takes | past the gate 0.01, seated 0.07 |
  | `acor_lever` 0.35 s, two takes | thrown open 0.05 to 0.09, home 0.21 to 0.25 |
  | `acor_shell` 0.1 s, two takes | 0.01 |
  | `virote_crank` 0.7 s, `virote_bolt` 0.08 s | ratchet 0 to 0.48, latch 0.54; the bolt clicks onto the rail 0.01 |
  | `estalo_open` 0.4 s, `estalo_load` 0.3 s, `estalo_close` 0.23 s | latch 0.01, barrels fall 0.22; a shell 0.01, the other 0.18; shut 0.02 |
  | `fagulha_cell_out` 0.33 s, `fagulha_cell_in` 0.3 s | catch 0.07, hiss 0.12 to 0.3; pushed in 0.01, locked 0.08 |

  `tools/audio/weapon_takes.py` builds them all; `tools/audio/mix_check.py <dir>` measures every kind of sound through the game's mixer.
- **Bots** buy all of it (and at times keep the rifle's money and take a better sidearm), tap the Fagulha within 14 m and charge it
  beyond, and shoot from the hip out of a half-done reload when somebody is within 12 m. They allow for the bolt's drop as well as
  their level leads a runner: easy and medium not at all.

## Aim punch (G8)

An enemy's hit kicks the hit player's **aim**, not only the picture: up by `Feel.aim_punch_deg(weapon_id)` and up to half
of that to a side, back in `Feel.AIM_PUNCH_RECOVER_SEC` (0.3 s). A shot fired meanwhile goes where the kicked view points.
By handling weight: Pilum, the sidearms, Karambit 1.0 degrees, Velox, Açor, Virote 1.25, Kairos 1.5, Brecha 2.0, Tormenta and the
Fagulha's rail 2.5. Fire and ash kick nothing;
a team-mate's hit kicks nothing. `PlayerController.aim_punch()` is the offset right now (pitch, yaw, radians); the view
gets `viewmodel.aim_punch(deg, dir)` at the hit. Bots are not kicked.

## Over the wire

`tests/test_net.gd` is a dedicated host and two players in their own processes over real sockets, 40 ms each way and 2 % of
packets lost: buying, double jump and tank, wall-run refuel, left-click throwables, Q and the draw lock, the four rifles'
damage, aim punch, medals, milestones and the profile. It takes about a minute and uses two ports between 7860 and 7869.
`tests/test_net_arsenal.gd` does the same for the Virote's bolt, the Fagulha's charge and a reload by rounds.
What a player holds (`nade`) is in the snapshot, so a spectator on another machine sees it too.

A wall can be run whatever its thickness (0.2 m and up is tested): the hand feels for it along its whole reach, 0.84 m from
the body's middle, and takes the nearest runnable box.

`MatchManager.reveals(id)`: Eyrie shows this machine's player that enemy through walls right now. The host decides (only it
runs the streak; `intel` comes in the snapshot), `BotController` puts the outline on (`avatar.set_revealed`). It sends nothing
extra: every client has always had every position in the snapshot.
