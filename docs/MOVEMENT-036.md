# Movement 0.3.6: the wall-jump, and the distances to build maps to

Every number in the tables under "Clear distances" and "Heights" is measured on real geometry by
`tests/run.sh --only test_movement.gd` (the test `the tables in the movement doc are what the moves measure`), which
fails when a table and the game differ by more than 5 cm. The rules live in `scripts/game/sim/MoveSim.gd`.

## What changed

| | 0.3.5 | 0.3.6 |
|---|---|---|
| Launch off a wall, up | 4.0 m/s | 6.2 m/s |
| Launch off a wall, out | 4.0 m/s | 3.8 m/s |
| Launch off a wall, forward | the speed of the run | the speed of the run + 1.8 m/s where the runner looks |
| Speed kept in the air | 9.5 m/s, quick kicks only | up to 10.5 m/s, every wall-jump |
| Up, on the 1st, 2nd and 3rd wall of a chain | 100 / 80 / 60 % | 100 / 90 / 80 % |
| Jump just past the end of a wall | burned the thrusters | the whole launch, for 0.12 s |
| Thrust left for the jump off a wall | what the first jump had not used | a new allowance of one full boost, as far as the tank goes |
| The same wall twice in one airtime | never | across a hole of 3.0 m or more |
| Gap cleared by a wall-jump alone | 4.0 m | 7.1 m |

- **Forward is where the runner looks**, kept between "along the wall" and "straight off it". Looking into the wall or back
  over the shoulder counts as along the wall. Straight ahead it is 9.9 m/s along and 3.6 m/s out.
- **A jump in the first 0.25 s on a wall, after a full run, or at the lip** all launch the same way and keep their speed
  until the thrusters light or the feet touch down. On the ground no more than 9.5 m/s is carried into the next hop.
- **Three walls** in one airtime are still the most, and the runs still get shorter (100 / 60 / 35 %).
- **The tank is the limit.** It holds two full boosts (50 each). A wall gives a new allowance, not fuel; running on it
  refills 16.7 a second as before.

## Clear distances

The gap in metres, edge to edge, between two floors of one height. *Safe* is a jump 0.2 m before the edge, *best* is the
last step on which the jump still counts. Catching the far edge with the hands (up to 1.25 m above the feet) counts as
clearing it. For the wall rows the wall ends where the gap starts: a plain jump on to it, 8 m of run past the near floor,
and the feet about 0.9 m above the floor at the launch.

| Move | Safe | Best |
|---|---|---|
| Plain jump (walking) | 4.35 | 4.75 |
| Sprint jump | 4.69 | 5.94 |
| Sprint jump + feather boost | 8.05 | 9.30 |
| Sprint jump + full boost | 10.09 | 11.46 |
| Wall-jump | 7.13 | 7.91 |
| Wall-jump + feather boost | 9.32 | 10.23 |
| Wall-jump + full boost | 10.61 | 11.68 |

A feather boost is 0.25 s of thrust, started 0.2 s after the jump: about a third of the tank. The most found off a wall,
over every start and length of the thrust, is 11.3 m. The launch drifts about 1 m away from the line of the wall before it
lands, so give the far floor 1.5 m to that side.

The widest alley, face to face, in which a jump off one wall catches the other with the feet no lower than they left
(looking 45 degrees off the wall):

| Transfer | Width |
|---|---|
| Wall to wall | 4.23 |
| Wall to wall + feather boost | 6.09 |
| Wall to wall + full boost | 6.57 |

A far floor that is higher or lower changes the safe distance:

| Far floor | Sprint jump | Sprint jump + full boost | Wall-jump | Wall-jump + feather | Wall-jump + full |
|---|---|---|---|---|---|
| 2 m higher | 3.6 | 8.5 | 5.2 | 8.1 | 9.1 |
| 1 m higher | 3.9 | 9.1 | 6.1 | 8.6 | 9.6 |
| level | 4.7 | 9.5 | 7.1 | 9.2 | 10.1 |
| 1 m lower | 5.4 | 9.9 | 8.0 | 9.7 | 10.4 |
| 2 m lower | 5.8 | 10.3 | 8.7 | 10.0 | 10.9 |
| 3 m lower | 6.3 | 10.7 | 9.4 | 10.5 | 11.2 |

## Heights

Metres above the floor the move starts from. *Ledge* adds the 1.25 m the hands reach.

| Move | Feet | Ledge |
|---|---|---|
| Jump | 1.15 | 2.40 |
| Jump + full boost (boost-up) | 4.11 | 5.36 |

With walls, the whole tank and perfect timing the feet get 7.05 m up off one wall (4.0 m before) and 9.4 m up between two
walls 1.6 m apart (4.2 m before). Alleys of 3 m and wider give no more than one wall does. So a roof nobody may reach needs
to be 8.5 m above the nearest floor beside a runnable wall, and 11 m above a narrow alley of two.

### What that opens on the maps that ship

Until 0.3.5 a 6 m roof was out of anybody's reach. It no longer is: one wall and one tank are enough. Found by running every
wall of every map both ways, before and after:

| Map | New for one player |
|---|---|
| Ribeira | the parapet of the bridge (4.2 m above the deck) and the chimney cap of the cafe (5.1 m above its floor). The flight ceiling at 8.4 m keeps every other roof closed |
| Drydock | the container stacks, shields and dividers (5.2 m), the four masts (6.9 m), the two crowns (7.8 m) |
| Kasbah | every 6.0 m roof, the top of the outer walls included |

The launch is stronger, so a route learnt on the old one wants the jump earlier. Of the two authored air routes on Ribeira
with a wall in them, the one from the Rua de Tras band to the mezzanine balcony lands best with the jump 14.4 m along its
line (59 of 153 timings; 17.4 m before) and is open from 12.9 to 17.4 m (15.9 to 18.1 before). The one into the gallery is
unchanged at 14 m and lands more often (78 of 153, 61 before).

Nobody gets out: bodies are held inside the bounds of the map at any height. A roof that has to stay closed needs an
invisible lid, a lower flight ceiling, or 8.5 m of wall.

## The same wall across a hole

A wall that has been run can be caught again in the same airtime only when all of this is true:

- the new stretch starts at least **3.0 m** on from where the feet left the wall, in the direction of flight;
- there is a hole between them at the height of the runner's chest (a stump below it or a lintel above it is still a hole);
- it is not yet the fourth wall of the chain.

An unbroken wall is one wall however many boxes it is built from, and however far along it the runner has flown. Pieces less
than 0.84 m apart count as unbroken. There is no climbing on the spot.

Share of 306 ways to do it that catch the far stretch (jump from 1.5 m before the lip to 0.7 m past it, three amounts of
steering, thrust lit after 0.1 to 0.45 s and held for up to 0.6 s), for a hole over a drop:

| Hole | Far stretch in line | Far stretch 0.85 m nearer to the runner | Far stretch 0.85 m further away |
|---|---|---|---|
| 3.0 m | 86 % | 43 % | 4 % |
| 5.6 m | 79 % | 41 % | 4 % |
| 6.0 m | 74 % | 34 % | 3 % |
| 8.0 m | 19 % | 14 % | 0 % |
| 10.0 m | 0 % | 0 % | 0 % |

In line it takes a feather boost: without thrust nobody gets back to the wall in time. The catch comes 0.8 to 1.0 s after
the jump. Build the two stretches in one line, or the far one nearer to the runner. **Never step it away from the runner.**

## Rules of thumb for a map

- A gap everybody clears with a sprint jump: 4.5 m. With a boost: 8 m.
- A crossing that asks for the wall: 15 m of drop with 8 m of runnable wall beside its first half and 7 m of gap after it. A
  wall-jump alone makes it; a boosted jump falls short by 4 m. With a feather boost the gap after the wall can be 9 m.
- A gap that stops everybody: 12.5 m between floors of one height, 14 m when the far one is 5 m lower, both counted from
  the end of the last runnable wall.
- A hole in a wall-run line: 5.5 to 6 m. Below 3 m it does not count as a hole.
- An alley for wall to wall: 3.5 to 4 m. Up to 6 m with a boost.
- A wall-run lasts at most 2.0 s and about 16 m on the first wall, 1.2 s on the second and 0.7 s on the third.
