# Parity audit: the browser game against the first Godot build

Specification: `shared/src/weapons.ts`, `server/src/gameRoom.ts`, `server/src/botAI.ts` of the browser game, and the
movement model of the cancelled overhaul (`wingshot-lab/move/shared/src/physics.ts`, built to the fixed movement
numbers). "Godot at audit" is commit 401be56. The last column is the state of this branch; it is kept up to date.

Legend: RIGHT = present and right, WRONG = present and wrong, MISSING = not there.

## Movement

| Rule | Specification | Godot at audit | Now |
| --- | --- | --- | --- |
| Simulation | fixed step, pure function of body + input + boxes, same on server and client | WRONG: `move_and_slide` at 120 Hz against engine physics, lerp-by-delta accelerations (frame-rate dependent) | done: `MoveSim.step`, 60 Hz, deterministic (test) |
| Walk / sprint / crouch | 5.4 / 7.6 / 3.4 m/s, one 55 m/s² rate for start, stop, turn | WRONG: speeds right, but reached by `lerp(16·dt)`: soft, never exact; stop is a separate 34 m/s² | done |
| Aimed speed | × 0.62 | RIGHT (kicks in at 35% scope) | done |
| Weapon speed | per weapon 0.86 to 1.09, Stoop × 1.2 | RIGHT | done |
| Plain jump | 7.2 m/s, gravity 22.5 up / 28 down, apex 1.15 m | WRONG: 6.8 m/s, gravity 20 both ways (1.16 m but floaty) | done |
| Jump buffer / coyote | 0.1 s each | MISSING | done |
| Thruster | 0.7 s meter; holds upward speed on a line 7.2 → 3.0 m/s; standing jump + full boost tops at 3.6 to 3.9 m; never lifts a body that has not jumped | WRONG: constant 28.5 m/s² up to 6.4 m/s for 0.7 s of fuel: the feet reach about 5.5 m, and it fires after walking off a roof too. This is the "boost through the entire map" | done: 3.77 m |
| Meter refill | ground only, 0.5 s after last use, full in 2.5 s | RIGHT in numbers; WRONG: wall-run and slide do not count as use | done |
| Forward speed while thrusting | sags to 6.6 m/s; air carries 7.7 m/s; air control steers, cannot stop or reverse | WRONG: full `lerp` to wish speed in the air (stop and reverse mid-air), up to 11.5 m/s | done |
| Boosted running jump | about 10 m, 11.35 m at the very best; 8 m gaps safe | WRONG: about 14 m | done |
| Wall-run | any wall 2.6 m or taller or a marked lane; 1.9 s; 8.5 m/s; chain of three at 100/60/35%; never the same wall plane twice; kick 4 out / 4 up, weaker each wall | WRONG: 2.0 s, any surface, same-wall rule by normal only (two parallel walls count as one), no chain decay, kick 6.2 out / 7.2 up (gains height every wall) | done |
| Slide | from above walk speed only; to 10 m/s; 0.8 s; 6 m; costs 15% of the meter; steers a little; slide jump adds no speed | WRONG: free, from 6 m/s, fixed direction, 0.68 s | done |
| Top speed | 11.5 m/s whatever is chained | RIGHT (cap), reachable far too easily | done |
| Mantle | ledge up to 1.25 m above the feet met in the air; 0.25 s climb, no teleport; windows climbed crouched | WRONG: teleports 35% of the way per tick while jump is held, no room check | done |
| Stairs | risers up to 0.48 m walked up, 0.35 m down, no airborne state; eye smoothed by `snap_y` | WRONG: 0.28 m step-up by `test_move`, falls on every step down | done |
| Hard landing | above 10 m/s costs up to half the speed and 0.25 s of heavy legs | MISSING | done |
| Flight ceiling | feet never above the top of the map bounds; a bumped head cuts thrust | MISSING | done |
| Standing up | needs head room (crouch and slide stay low under a beam) | MISSING | done |
| Body | 0.42 m half-width box, 1.82 / 1.15 / 0.85 m tall; eye 1.62 / 0.98 / 0.72 | WRONG: 0.34 m capsule 1.80 m, eye 1.64 / 1.06, no slide height | done |
| Camera feel | (client) bob, landing dip, wall-run tilt, sprint and slide field of view | partly: tilt and FOV push; no bob, no landing dip | done: bob by distance walked (16 mm, off when scoped or in the air), landing dip by impact, 8° wall-run tilt, field of view +5 sprint / +8 slide / +6.5 wall-run / +4.5 thruster. Not yet judged by a person playing |

## Weapons

| Rule | Specification | Godot at audit | Now |
| --- | --- | --- | --- |
| Damage head / body / leg, cost, kill reward, magazine, reserve, reload, bolt, range, speed, wallbang depth | table in `weapons.ts` | RIGHT for all six | done (test compares every number) |
| Scope-in time | Shrike 0.30 | WRONG: 0.28 | done (test) |
| Hip spread | Shrike 0.035, Pilum 0.075, Tormenta 0.09, Kairos 0.07 | WRONG: 0.032, 0.072, 0.088, 0.068 | done (test): values as in weapons.ts |
| Move / airborne spread | Shrike 0.03 / 0.045 | WRONG: 0.028 / 0.042 | done |
| Recoil, aimed FOV | Shrike 0.11 / 0.02, FOV 62 | WRONG: 0.095 / 0.018, FOV 64 | done |
| Forgiving hit shapes (`hitboxPad`) | Tormenta 0.09, Kairos 0.03, Karambit 0.05 | MISSING | done |
| Spread formula | zero at scope-in (0.85), × (1 − 0.5·progress) before | WRONG: × (1 − 0.55·progress); an unscoped Shrike is never accurate | done (test) |
| Scope kicked out by the bolt | scoped rifles leave the scope until the bolt is home | MISSING | done |
| Un-scope speed | twice as fast as scoping in | WRONG: same speed | done |
| Auto reload on empty, reload cancels on weapon switch | yes | partly (only when firing empty) | done |
| Fire grace | a shot 0.05 s before the bolt is home counts | MISSING | done |
| Damage fall-off | none in the specification | none | none (as specified) |
| Wallbangs | every box no thicker along the ray than the penetration left; 80% damage per wall | WRONG: probes backward from `penetration + 5 cm`, so a thin wall with a second wall close behind is never pierced; passing a teammate eats range twice | done (test) |
| Hit zones | head / body / leg | RIGHT (three capsules) | done (test): each limb is its own shape; on the host and on a dedicated server alike they are read from the avatar each tick |
| Quickscope / no-scope tags | no-scope below 51% scope; quickscope within scope time + 0.35 s | WRONG: fixed 0.45 s, no-scope below 25% | done |
| Grenades: throw | 19.5 m/s (smoke 16) + 3.4 up + 35% of own speed, from 0.55 m ahead of the eye | WRONG: 17.5 + 3.8, no carry | done |
| Grenades: fuse | flash 1.35, frag 1.85, smoke 1.3 s then 14 s of cloud to 4.8 m | WRONG: 1.5 / 2.1 / 1.7 | done, **changed by the owner**: no frag. Flash 1.35 s, smoke 1.3 s then **15 s** of cloud, molly breaks on the first floor it meets (2 s in the air at most) and burns 7 s (test) |
| Grenades: flight | swept ball: bounce 0.42, grip 0.74, rolls and settles (overhaul) | WRONG: reflect × 0.48 on one ray, sticks in corners | done (test) |
| Frag | 92 at the centre to 0 at 8.5 m, hurts the thrower, not teammates, $300 kill | WRONG: 115 over 7.5 m, never hurts the thrower, paid as a Shrike kill | **removed by the owner** (deliberate difference). In its place the molly: ground fire, 20 to 40 damage a second only while stood in, spreads to about 3 m, stopped by walls and smoke, burns its thrower, not the team; $400; a kill pays $300 (test) |
| Flash | 16 m, needs line of sight, scaled by how directly you look at it, fades 0.42/s; blinds bots | WRONG: local camera only, 24 m, bots immune | done (test) |
| Smoke | blocks bot sight | MISSING | done; smoke also puts out fire (test) |

## Search and Destroy

| Rule | Specification | Godot at audit | Now |
| --- | --- | --- | --- |
| Teams | 5 v 5, bots fill, humans replace bots | partly: always 1 human + 9 bots | done |
| Round clock | buy 12 s, round 105 s, fuse 40 s, round end 4.5 s (7 s after a kill), match end 14 s | WRONG: round 115 s, no kill delay | done (test) |
| First to 7, half-time after round 6 | sides and scores swap, money back to $800, loadouts reset | RIGHT, but streaks were not reset | done (test) |
| Overtime | none: 13 rounds always produce a winner | none | none (as specified) |
| Start money, cap | $800, $16,000 | RIGHT | done (test) |
| Win pay | elimination 3250, time 3250, detonation 3500, defuse 3500 | WRONG: time expiry paid by string match, always 3250 by luck | done (test) |
| Loss bonus | 1400 +500 per loss in a row, cap 3400 | RIGHT | done (test) |
| Saving on time-out | attackers alive when the clock runs out get no loss money | MISSING | done (test) |
| Plant bonus | planter $300; every attacker $800 when planted but lost | WRONG: team bonus only when defused, also paid to winners' side check | done (test) |
| Defuse bonus | $300 | RIGHT | done (test) |
| Kill reward | per weapon (Shrike 600 ... Kairos 100, Karambit 1500), frag and bomb 300 | RIGHT for guns | done (test); molly and bomb 300 |
| Rebuy on death, keep on survival | die: back to the Shrike, no kit, no grenades. Survive: keep all | WRONG: weapon and kit reset, grenades kept for ever | done (test) |
| Buying | buy phase only, alive only; kit defenders only; flash × 2, frag × 1, smoke × 1; fresh ammo | RIGHT (messages differ) | done (test): flash × 2, smoke × 1, molly × 1, no frag |
| Bomb carrier | random attacker, a human first | WRONG: always the local player | done |
| Plant | 3.2 s, on the ground, inside the site, frozen while planting | WRONG: within 1 m of the site, moving and airborne allowed | done (test) |
| Defuse | 5.5 s, 3.5 s with a kit, within 2.2 m, one defuser at a time, frozen, progress lost on release | WRONG: 2.6 m (3.0 for bots), not frozen, several at once | done (test) |
| Dropped bomb | drops where the carrier dies, any attacker picks it up within 1.35 m | WRONG: drops but can never be picked up: the round cannot be won by planting | done |
| Detonation | 180 damage at the centre falling to 0 at 18 m | MISSING | done (test) |
| Round end | defenders dead → attack; attackers dead and no bomb down → defence; time → defence | RIGHT | done (test) |
| Assists | 40+ damage, 50 streak points | MISSING | done |
| Joining mid-round | wait dead until the next round | MISSING (no joining at all) | done (seen in the network run: a late joiner watches until the next round) |

## Free for All

| Rule | Specification | Godot at audit | Now |
| --- | --- | --- | --- |
| 15 players, Kairos for all, first to 30 | yes | RIGHT | done (test); since 0.3.1 the guns of your own class, first to 40 |
| Respawn | bots after 2 s; humans when the killcam ends or is skipped, at most 10 s | WRONG: 3.2 s / 2.2 s | done (test) |
| Spawn choice | a waypoint no living player can see, farthest from them all, a little luck | WRONG: farthest only, no sight check; first spawns every 4th waypoint | done (test); never back where the player just fell |
| Spawn shield | 1.5 s, ends on firing | MISSING | done (test) |
| No money, no streaks, no buying | yes | WRONG: streaks earned | done (test) |
| Match end | winner announced, 14 s, back to lobby | partly | done: winner announced, 14 s. A dedicated server, or a host with guests, then starts again; alone the end screen stays, with PLAY AGAIN |

## Streaks

| Rule | Specification | Godot at audit | Now |
| --- | --- | --- | --- |
| Earning | kill 100, assist 50, plant 100, defuse 100; Kite 300, Stoop 500, Eyrie 800; one of each held; counter restarts after 800; lost on death | WRONG: only the highest reached is held, counter never restarts | done (test) |
| Kite / Eyrie | for the whole team, 6 s / 8 s | WRONG: only the user | done (test) |
| Stoop | 10 s: meter always full, speed × 1.2 | RIGHT | done (test) |

## Bots

| Rule | Specification | Godot at audit | Now |
| --- | --- | --- | --- |
| Movement | same body and rules as a player | WRONG: own 5 m/s glide, jumps when touching a wall | done: a bot presses the same keys as a player and runs through the same simulation |
| Path | waypoint graph | WRONG: random waypoint within 32 m in a straight line (walks into walls) | done: shortest path over the waypoint graph (remembered per goal), nearest reachable start point, hop, sidestep and re-route when stuck |
| Sight | cone by skill, 8 m earshot, line of sight, smoke | WRONG: sees all round to 58 m, through smoke | done; also turns to gunshots within 40 m |
| Aim | reaction time, aim speed, tracking lag, per-shot error, head share; three levels | WRONG: instant perfect aim plus cone spread, shoots from the hip | done, then retuned on the owner's word (see the differences below): easy, medium, hard, elite |
| Buying | by role and money | WRONG: dearest affordable, in the rules code | done; buys a molly in place of the frag |
| Objective | plant at the round's site, guard, retake, defuse (closest), pick up the bomb | WRONG: carrier walks to a site by hash; everyone runs to the bomb | done (bot-only matches finish with plants, defuses and a winner: test) |
| Map knowledge | routes, holds, post-plant spots, plant spots, lurks, ledges (Ribeira) | MISSING | done: routes, holds with their look points, post-plant and plant spots, lurks, ledges; one plan per round so no two bots share a spot |
| Grenades, thruster, wall-run, slide | used | MISSING | done, measured in a full bot match: 15 s wall-running, 20 s sliding, 58 s on the thruster, 24 flashes, 17 smokes, 27 mollies |

## Multiplayer

| Rule | Specification | Godot at audit | Now |
| --- | --- | --- | --- |
| Host and join | one hosts, others join by address | WRONG: opens a socket and nothing else: no player ever appears | done (`NetManager.host_game` / `join_game`) |
| Dedicated server | headless | MISSING | done (`--server --port N`) |
| Authority | host decides hits, money, rounds | MISSING | done: clients send keys only |
| Own movement | predicted, corrected smoothly | MISSING | done: 0 corrections over a whole match on both clients in the local proof |
| Other players | interpolated | MISSING | done: drawn a tenth of a second in the past between two real positions |
| Shots | judged where the target was on the shooter's screen | MISSING (the browser game trusted the client within 2.5 m) | done (test): rewound to what the shooter saw, half a second at most |
| Join mid-match, leave, host quits | handled | MISSING | done (proved: a late joiner takes a bot's seat, a leaver is removed, a client whose host quits returns to the menu) |

## Deliberate differences from the browser game (owner's decisions)

| What | Browser game | Here | Why |
|---|---|---|---|
| Shrike aim-in time | 0.30 s | 0.18 s | Owner: the sidearm must feel instant |
| Bots | four levels, medium by default | slower and less sure at every level: reactions 0.25 to 0.45 s on medium, a turn-rate limit, a swing that overshoots and settles, misses that grow with the target's speed and distance, no shot without sight; easy by default, elite is the old hard | Owner: bots were too strong |
| Exo meter | one full jump per meter | 1.45 jumps per meter, same burn per jump, refill in about 2 s | Owner: it emptied too fast |
| Weight | instant starts and stops | starts and stops take 0.15 to 0.2 s, sprint builds up, hard landings cost speed, a slide commits for 0.25 s, a heavy rifle shot slows for 0.35 s; top speed, jump heights and gaps unchanged | Owner: movement had no mass |
| Weapon inspect | could run under an aim | ends the moment the player aims, fires, reloads, sprints, switches or throws | Owner's play session |
