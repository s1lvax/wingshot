// New shot recordings: three close takes and one distant one per weapon, through the shared generator library, which keeps
// the ledger and stops at the reserve.   node tools/audio/gen_shots.mjs <folder of lib.mjs> [weapon ...]
// A raw take that is already there is not bought again. Writes assets/audio/sfx/gun_<weapon>_NN.mp3 and gun_<weapon>_far_01.mp3.
// The five newer weapons (acor brecha virote estalo fagulha) only get their raw takes here: weapon_takes.py layers those with
// real recordings and shot_master.py finishes them.
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const [libDir, ...only] = process.argv.slice(2);
const { RAW, exists, master, sfx, spent } = await import(pathToFileURL(path.join(path.resolve(libDir), 'lib.mjs')));
const OUT = path.join(path.dirname(fileURLToPath(import.meta.url)), '../../assets/audio/sfx');
const END = 'Starts instantly. Exactly one shot, no second shot, no bolt or reload sounds, no voice, no music.';

// Worst-sounding first: [weapon, close, distant]
const GUNS = [
  ['shrike', 'A single gunshot from a huge .500 magnum revolver outdoors, recorded close: a deafening hard crack, a deep heavy chest punch right under it, then a rough blast tail slapping off stone walls.',
    'A single magnum revolver shot heard from two hundred metres away across a stone town: a dull heavy pop, then a rolling echo between buildings.'],
  ['merlin', 'A single gunshot from a light bolt-action hunting rifle outdoors, recorded close: a vicious sharp whip-crack, a tight low thump, then a quick hard echo slapping off stone walls.',
    'A single hunting rifle shot heard from two hundred metres away across a stone town: a thin sharp crack, then a rolling echo between buildings.'],
  ['harrier', 'A single gunshot from a .50 calibre bolt-action anti-materiel rifle outdoors, recorded close: a brutal explosive crack, a massive deep low-frequency concussion, a harsh muzzle-brake roar, then a long rolling echo through city streets.',
    'A single .50 calibre rifle shot heard from three hundred metres away across a stone town: a deep heavy boom, then a long thunder-like echo rolling between buildings.'],
  ['kestrel', 'A single gunshot from a modern semi-automatic marksman rifle outdoors, recorded close: a tight explosive crack with a hard punchy body and a short snappy echo off concrete.',
    'A single marksman rifle shot heard from two hundred metres away across a stone town: a quick flat crack, then a short echo between buildings.'],
  ['peregrine', 'A single shot from an enormous railgun-like cannon rifle outdoors, recorded close: a tearing supersonic crack, a colossal deep concussion, long steel barrel ringing, then a deep echo rolling away through city streets.',
    'A single enormous cannon rifle shot heard from three hundred metres away across a stone town: a sharp tear in the air, a deep boom, then a long rolling echo.'],
];

const ONE = 'Starts instantly. Exactly one shot, no second shot, no handling sounds, no voice, no music.';
const ONCE = 'Starts instantly. No gunshot, no voice, no music, no background noise.';
const NEWER = { // weapon: [[take, seconds, prompt, loop], ...]
  brecha: [1, 2].map((n) => [`gun_brecha_0${n}`, 2, `A single gunshot from a heavy 12 gauge breaching shotgun firing one solid slug outdoors, recorded close: an enormous deep boom, a crushing low-frequency punch in the chest, a rough hard blast on top, then a short thick roar slapping off stone walls. ${ONE}`]),
  acor: [...[1, 2].map((n) => [`gun_acor_0${n}`, 2, `A single gunshot from a short lever-action carbine outdoors, recorded close: a sharp dry snappy crack, a tight quick punch right under it, then a short bright echo slapping off stone walls. ${ONE}`]),
    ['acor_lever_01', 1, `The lever of a lever-action rifle worked once, recorded very close: thrown forward and snapped back, two crisp bright steel clacks with a light brass ring between them. ${ONCE}`]],
  estalo: [...[1, 2].map((n) => [`gun_estalo_0${n}`, 1.5, `A single gunshot from a short-barrelled double-barrel pistol outdoors, recorded close: a compact explosive bark, a hard punchy pop with a blunt low kick, gone quickly, with a short rough slap off stone walls. ${ONE}`]),
    ['estalo_open_01', 1, `A break-action pistol snapped open, recorded very close: a steel latch click, then a crisp heavy hinge clunk and two brass cases springing out. ${ONCE}`],
    ['estalo_close_01', 1, `A break-action pistol flicked shut, recorded very close: one hard solid steel clack as the barrels lock, with a short brass ring. ${ONCE}`]],
  virote: [...[1, 2].map((n) => [`gun_virote_0${n}`, 1, `A small carbon crossbow released once, recorded very close and dry: a tight muted string snap with a soft limb thump, then the bolt slicing away through the air. ${ONCE}`]),
    ...[1, 2].map((n) => [`bolt_stick_0${n}`, 1, `A carbon crossbow bolt strikes a thick wooden beam and stops dead, recorded close: one hard solid thunk with a very short quiver of the shaft. ${ONCE}`])],
  fagulha: [...[1, 2].map((n) => [`gun_fagulha_0${n}`, 1, `A single quick shot from a small electromagnetic coil pistol, recorded close: a bright crisp electric snap with a tight metallic crack, then a tiny airy zap. Dry, light and fast. ${ONE}`]),
    ...[1, 2].map((n) => [`gun_rail_0${n}`, 2, `A single shot from a compact railgun emptying its capacitors outdoors, recorded close: a violent piercing electric crack like lightning striking right beside you, a hard metallic slam and a deep punch under it, then a crackling ionised tail. ${ONE}`]),
    ...[1, 2].map((n) => [`rail_arc_0${n}`, 1, `One huge high-voltage arc snapping across a gap, recorded very close and dry: a piercing bright electric crack, then a harsh buzzing zap that drops in pitch and dies within half a second. ${ONCE}`]),
    ['gun_rail_far_01', 3, `A single railgun shot heard from three hundred metres away across a stone town: a thin sharp electric crack like distant lightning, then a rolling echo between buildings. ${ONE}`],
    ['coil_charge_01', 2, 'A steady high-voltage capacitor whine with humming electromagnetic coils under tension, close and clean, the same all the way through. No clicks, no crackle, no voice, no music.', true]],
};
for (const [id, seconds, prompt, loop] of only.flatMap((w) => NEWER[w] ?? [])) {
  const raw = path.join(RAW, 'sfx', `${id}.opus`);
  if (!exists(raw)) await sfx({ prompt, seconds, loop, influence: 0.5, rawPath: raw, id: `sfx/${id}` });
  console.log(id, 'ledger', spent());
}

for (const [gun, close, far] of GUNS.filter((g) => !only.length || only.includes(g[0]))) {
  const takes = [1, 2, 3].map((n) => ({ id: `gun_${gun}_0${n}`, prompt: `${close} ${END}`, seconds: 2 }));
  takes.push({ id: `gun_${gun}_far_01`, prompt: `${far} ${END}`, seconds: 3 });
  for (const t of takes) {
    const raw = path.join(RAW, 'sfx', `${t.id}.opus`);
    if (!exists(raw)) await sfx({ prompt: t.prompt, seconds: t.seconds, influence: 0.5, rawPath: raw, id: `sfx/${t.id}` });
    const m = await master(raw, path.join(OUT, `${t.id}.mp3`), { mode: 'peak', peakDb: -1, mono: true, fadeOut: 0.2 });
    console.log(t.id, m.duration?.toFixed(2), 'ledger', spent());
  }
}
