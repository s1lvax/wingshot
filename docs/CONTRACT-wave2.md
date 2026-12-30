# Contract, wave 2: accounts, levels, classes, skins, lobby

What `ws/game` adds and what the interface, the arms and the lead can count on. Names and shapes here do not change.
The match itself is in `GAME-API.md`.

| what | where |
| --- | --- |
| account server | `tools/accounts/server.py`, `wingshot-accounts.service`, `test_server.py` |
| account client | `scripts/net/AccountManager.gd` (autoload `AccountManager`) |
| XP, levels, packs earned, unlocks | `scripts/game/Progression.gd` (`Progression`, static) |
| attachments, perks, classes | `scripts/game/LoadoutDB.gd` (`LoadoutDB`, static) |
| skins, packs, paint | `scripts/game/SkinCatalog.gd` (`SkinCatalog`, static), `shaders/weapon_skin.gdshader` |
| Mythic trails, kill effects, reticles, banners | `scripts/game/MythicCatalog.gd` (`MythicCatalog`, static), see 3b |
| classes in a match, lobby | `scripts/game/MatchManager.gd`, last two sections |
| over the network | `scripts/net/NetManager.gd` |

Two rules. **The three static classes never save**: whoever changes `MatchManager.profile` calls
`MatchManager.save_profile()` afterwards, which also sends it to the account. **What they return is a plain dictionary**
whose keys are all there every time.

---

## 1. The profile

`MatchManager.profile`, kept in `user://wingshot_profile.cfg`. `load_profile()` completes an older or damaged one and never
takes away what was earned. New in wave 2:

| key | shape |
| --- | --- |
| `xp` | int, XP since the last prestige |
| `prestige` | int |
| `packs` | `{"field": int, "tactical": int, "apex": int, "vault": int}`, unopened. A new career has one field pack. |
| `unlocked_skins` | array of `"weapon:skin"`, for example `"merlin:solar"`. Pack skins only. |
| `vault_claimed` | int, how many stars of prestige have paid their Prestige Vault. `ensure()` pays what is missing: `prestige - vault_claimed` |
| `unlocked_mythics` | array of `"kind:id"`, for example `"skin:void"`, `"trail:solar_arc"`. Each is open for every weapon. |
| `mythic_equipped` | `{"trail": id, "kill": id, "banner": id}`, `""` = none. A Mythic reticle is chosen for each rifle in `UIPrefs.reticles`. |
| `weapon_skins` | `{weapon id: pack skin put on}`. The interface writes it. Missing or `""` = the mastery finish shows. |
| `last_match_xp` | what `award_match_xp()` returned last, `{}` before the first match |
| `classes` | array of five classes, see 4 |
| `active_class` | int, 0 to 4 |

Already there and used: `mastery` `{weapon: float}` (kills as the finishes count them, **a bot is a third of a kill**),
`kills_by_weapon`, `medals`, `milestones`, `matches`, `wins`, `kills`.

`MatchManager.new_profile() -> Dictionary`: a career that has not begun.
Signal `MatchManager.profile_saved`: the profile was written on this machine.

---

## 2. Progression

| constant | |
| --- | --- |
| `MAX_LEVEL` 60, `XP_FIRST` 1000, `XP_STEP` 150 | level 1 to 2 takes 1000 XP, each level after that 150 more |
| `XP_AWARDS` | kill 100, headshot 40, longshot 60, noscope 60, wallbang 60, medal 75, match_complete 250, match_win 500 |
| `XP_NAMES` | the same keys, as words for a screen |
| `ATTACH_UNLOCKS` | fast_mag 25, ext_mag 50, laser 100 (kills with that weapon) |
| `BUTTERFLY_CAREER_LEVEL` 15, `BUTTERFLY_KNIFE_KILLS` 50 | either one opens it |
| `TITLES` | Fledgling, Talon, Raptor, Stoop, Apex, Wingshot: one for each ten levels |
| `FIRST_PACKS` | what a new career starts with |

| function | returns |
| --- | --- |
| `ensure(profile)` | the same profile, with the keys of section 1 (classes: `LoadoutDB.ensure_classes`) |
| `xp_for(level)` | int, XP from that level to the next |
| `pack_at(level)` | the pack a level brings: every 10th `apex`, else every 5th `tactical`, else every 2nd `field`, else `""` |
| `level_info(profile)` | see below |
| `prestige_up(profile)` | bool. Only at level 60: `prestige` + 1, `xp` = 0, one Apex Pack and one Prestige Vault |
| `award_xp(profile, amount, reason = "")` | `{amount, reason, level_before, level_after, packs_earned, unlocks}` |
| `award_match_xp(profile, stats)` | see below; also kept in `profile["last_match_xp"]` |
| `weapon_kills(profile, weapon)` | int, from `mastery` |
| `weapon_level(profile, weapon)` | 0 to 3: how many attachments are open |
| `next_weapon_unlock(profile, weapon)` | `{id, need, have}`. `id` is an attachment, `"butterfly"` for the knife, `""` when nothing is left |
| `is_attachment_unlocked(profile, weapon, attachment)` | bool |
| `is_butterfly_unlocked(profile)` | bool. Prestige does not take it back. |

```
level_info -> {level: 1..60, prestige, xp, into, need, tier: 0..5, title,
               next_unlock: {level, id, name}}        id: "field" "tactical" "apex" "butterfly" "prestige"
```
`into` of `need` is the bar to the next level. At level 60 both are the same and the bar is full.

```
award_match_xp -> {total, items: [{id, name, count, xp}], level_before, level_after,
                   prestige_before, prestige_after,       (the same two: a match does not raise it)
                   packs_earned: [tier, ...], unlocks: ["butterfly" or "weapon:attachment", ...]}
```
`stats` counts what `XP_AWARDS` names, and `"weapon_kills": {weapon: mastery the match added}`, which pays nothing and only
says what those kills opened. `items` has only what happened. `xp` of an item is for all of its `count`.

The match pays by itself, on every machine for its own player, as `match_ended` comes: not in free play, not without a
profile (tests, servers, `--autoplay`). Whoever leaves early gets nothing.

---

## 3. Skins and packs

```
SKINS[id] = {name, rarity, source: "mastery" | "pack", base_color, accent_color, metallic, roughness,
             pattern_id: 0..14, emission_strength, universal: true (Mythic only)}
```
Mastery: `carbon`, `gilt`, `ember`. Packs: `hazard`, `ivory` (common), `cobalt`, `relic` (rare), `obsidian`, `crimson` (epic),
`azulejo`, `solar`, `aurora` (legendary). A skin belongs to one weapon, except the Mythic ones: `void`, `kintsugi`, `reactive`,
`damascus`, `prismatic` are opened once for all twelve (`is_universal(skin)`).

| constant | |
| --- | --- |
| `RARITY_COLORS` | `{common, rare, epic, legendary, mythic: Color}` |
| `REFUNDS` | XP for one that is there already: 100, 250, 500, 1000, 2500 |
| `PACK_TIERS[tier]` | `{name, desc, accent: Color, weights: {rarity: int}}`. Weights: field 70/24/5/1, tactical 40/42/14/4, apex 0/89/76/32/3 (of 200: 1.5% Mythic an item), vault 0/0/15/55/30 |
| `PACK_ITEMS` | 3 |

| function | |
| --- | --- |
| `is_unlocked(profile, weapon, skin) -> bool` | Carbon always, a mastery finish by its kills (`WeaponDB.MASTERY`), a pack skin if it was drawn |
| `worn(profile, weapon) -> String` | the pack skin that shows, `""` = the mastery finish does |
| `is_pack_skin(skin) -> bool` | |
| `open_pack(profile, tier, rng = null) -> Dictionary` | takes one pack and gives what was in it. Save afterwards. |
| `apply_skin(root, skin, glare = 0.3)` | paints every mesh under `root`; `"carbon"` puts the original back. `glare` 1 is for the interface's own stage, which bears more of a Mythic paint's light than a map |
| `feed(root, kill_streak)` | how hot a Reactive Core burns; any other skin takes no notice. `ViewmodelRig` and `Avatar` do it |
| `showcase(seconds) -> float` | the kills to `feed` where nobody is playing: it warms up and cools down every 15 s |

```
open_pack -> {ok, tier, items: [3 of these], error: "" | "No packs" | "No such pack"}
item       = {kind: "skin" | "trail" | "kill" | "reticle" | "banner", id, name, rarity, weapon_id, color: Color, duplicate: bool, xp_refund: int}
```
`weapon_id` is `""` for a Mythic item: it is for all of them.
The refund is paid already when the items are shown, and may have raised the level and brought another pack.

`weapon_skin.gdshader` goes over the weapon's own maps (colour, normals, roughness, metal, shade, glow), so it adds no texture.
It paints the bare metal; lettering, rubber, glass and what glows stay. Its uniforms are the skin's own numbers by name,
and `unit`, the metres one unit of the pattern takes. The Mythic patterns (10 to 14) move with `motion_scale`, which `SkinCatalog`
holds at 0 while `GameConfig.reduce_motion` is on.

To the rest of the game a pack skin **is a finish**: `WeaponDB.local_finish(weapon)` returns it, a combatant's `finishes` holds
it, `WeaponDB.get_world_model(weapon, finish)` comes painted. There is no `<weapon>_<skin>.glb`: `get_model_path` gives the
Carbon file for it. Whoever loads that file directly calls `SkinCatalog.apply_skin(node, finish)`, as `ViewmodelRig` does.

## 3b. Mythic items that are not paint

`MythicCatalog.TRAILS`, `KILLS`, `RETICLES`, `BANNERS`: `{id: {name, color, hot, style}}`, by kind in `TABLES`.

| function | |
| --- | --- |
| `all() -> Array[String]` | everything a Mythic draw can bring, as `"kind:id"`, the five skins among it |
| `about(kind, id) -> Dictionary` | its entry, `{}` if there is none |
| `owns(profile, kind, id) -> bool` | |
| `equip(profile, kind, id) -> bool` | trail, kill or banner; `""` takes it off. Save afterwards. |
| `worn(profile)`, `known(asked)` | `{trail, kill, banner}` without the empty ones: what the profile may wear; what another machine sent, if it exists |
| `reticle(profile, asked) -> String` | the reticle a scope may show, `"mildot"` for a Mythic one that is not open |
| `of(player id, kind) -> Dictionary` | the entry of what a player of the match has on |

`GameConfig.look()`, a combatant and its row in the roster carry `mythic`: `{trail, kill, banner}`, only what is on. A host takes a
guest's word for what is unlocked, as for the skins, and drops an id it does not know.

Where they show: trails in `BulletCam` and in `FXManager.shot()` (everybody sees the colour, the shooter alone the wake), kill
effects in `FXManager.kill_effect()`, reticles in `ScopeOverlay`, banners on `KillFrame`, in the line-up at the end (`Podium`) and
on `PageCareer`.

---

## 4. Classes, attachments, perks

```
class = {name: up to 16 letters, primary, secondary, melee: "knife" | "butterfly",
         attachments: {primary: {mag: "" | "fast_mag" | "ext_mag", laser: "" | "laser"}, secondary: {mag, laser}},
         perk1: "" | "sleight" | "ghoststep" | "overclock",
         perk2: "" | "scavenger" | "deadeye" | "tracker"}
```

| constant | |
| --- | --- |
| `ATTACHMENTS[id]` | `{name, slot: "mag" \| "laser", unlock_kills, desc, mag_mult, reload_mult, ads_mult, recoil_mult}` |
| `PERKS[id]` | `{name, slot: "mobility" \| "combat", desc, ...}` and what it changes, by the names below |
| `PERK_SLOTS` | `{perk1: "mobility", perk2: "combat"}` |
| `GUN_SLOTS`, `PART_SLOTS` | `["primary", "secondary"]`, `["mag", "laser"]` |
| `PLAIN` | the keys a class can change, as they are without one |
| `NAME_MAX` | 16 |

| function | |
| --- | --- |
| `default_classes() -> Array` | Recon, Rusher, Marksman, Ghost, Custom 5 |
| `ensure_classes(profile) -> Array` | `profile["classes"]`, completed in place: the array and the classes in it stay the same objects |
| `get_active_class(profile) -> Dictionary` | the class itself, not a copy |
| `sanitize_class(raw, profile, check_locks = true) -> Dictionary` | a copy with only what exists, fits and is open. A wrong gun becomes the first preset's, a wrong part or perk `""`. |
| `blade(melee) -> String` | the weapon id for a class's blade: `"butterfly"` once `WeaponDB.WEAPONS` has it, `"knife"` until then |
| `effective_spec(weapon, {mag, laser}, [perks]) -> Dictionary` | the weapon's numbers with all of it, a copy |
| `perk(perks, key) -> Variant` | one of `PLAIN`'s keys for these perks |

`effective_spec` has everything of `WeaponDB.get_spec(weapon)`. Changed in place: `mag_size` (rounded, at least 1), `reload_time`,
`reload_start` / `reload_shell` / `reload_end`, `ads_time`, `draw_block`, `recoil_pitch` and `recoil_yaw` (in `charged` too).
Added:

| key | without a class | |
| --- | --- | --- |
| `swap_mult`, `recoil_mult` | 1.0 | already in the numbers above |
| `sway_mult`, `breath_mult`, `punch_mult` | 1.0 | Deadeye |
| `ads_move_mult` | 1.0 | Ghoststep: aiming or crouching on the ground |
| `boost_regen_mult` | 1.0 | Overclock |
| `footstep_db` | 0.0 | Ghoststep |
| `heal_on_kill`, `refill_mag_on_kill` | 0, false | Scavenger |
| `reveal_sec` | 0.0 | Tracker |
| `attachments`, `perks` | `{mag, laser}`, `[ids]` | what counted |

`sprint_out` stays the weapon's: nothing in the contract changes it.

### In a match

| call | |
| --- | --- |
| `MatchManager.select_class(id, class_idx, class_data = {}) -> Dictionary` | takes class number `class_idx`, or `class_data` in its place. Returns it as taken, `{}` if there is none. For this machine's player it is checked against the profile, stored there, saved, and on a guest's machine sent to the host. |
| `NetManager.send_class(class_idx, class_data)` | guest: the class to the host, without what is still locked. Before the connection stands it does nothing: the class goes along with the look. |
| `MatchManager.spec_of(id, weapon) -> Dictionary` | the numbers of a weapon in that player's hands. **Read this, not `WeaponDB.get_spec`, for what a class can change.** Same on host and guest. Not to be written to. |
| `MatchManager.parts_on(c, weapon) -> {mag, laser}` | what is mounted on it, for the models |

A combatant (and its row in the roster, so everybody has it) carries what is **worn**. These are replaced, never changed in place:

| key | |
| --- | --- |
| `attachments` | `{primary: {weapon, mag, laser}, secondary: {...}}`, a slot only if something is on it, and only for that weapon |
| `perks` | `["sleight", "tracker"]` |
| `melee` | `"knife"` or `"butterfly"`, the choice. `get_active_weapon(c)` gives the blade that is there. |
| `skins` | `{weapon: pack skin}`, the part of `finishes` that comes out of packs |

`_priv[id]` on the host: `loadout_class` (the class chosen), `class_due` (still to be put on), `specs` (the sums of `spec_of`, on a
guest too), `level`.

When a class is put on, and what it gives:

| mode | when | guns |
| --- | --- | --- |
| Search and Destroy | in the buy phase at once, else next round | still bought. The class's own gun comes with its attachments, another has none. |
| Free for All | next life (in stage's preparation phase at once) | both, whatever they are (`ffa_weapon`, `ffa_secondary`) |
| One in the Chamber | next life | one bullet stays one bullet; Scavenger only heals |
| Free play | at once | both |

Bots have no class. What each perk does is computed in the simulation, on the host and in the guest's own prediction alike:
Scavenger +25 HP and one magazine (gun first, the rest in reserve, never above the weapon's reserve limit); Tracker marks who
was hit for 2 s, **for the attacker only**, until they die: `reveal_timers {id: seconds}`, read by `reveals(id)` as the Eyrie is.

`GameConfig.look()` now also has `level` and `class`. A host takes a guest's word for what is unlocked, as it does for the mastery finishes.

---

## 5. Lobby

It starts by itself: nobody has to be ready. `MatchManager.lobby_state`, the same on host and guests. Signal
`MatchManager.lobby_changed(state)`: anything in it changed; during the countdown once a second (`countdown` itself runs smoothly).

```
{status: "idle" | "waiting" | "countdown" | "in_match",
 mode: "snd" | "ffa" | "oitc" | "freeplay", map_id, rotation: ["ribeira", "freight", "sandgate"],
 votes: {player id: map id}, countdown: seconds left,
 players: [{id, name, level, operator, ready: true, host: bool}]}
```
`waiting` is an open lobby with nobody in it (an empty server). `ready` only stays for older games.
`operator` is the attack side's. `host` marks who may set and start: the hosting player, or on a server the first one in.

| host or offline (`MatchManager`) | from any machine (`NetManager`) | |
| --- | --- | --- |
| `enter_lobby(mode = "", map = "")` | | opens it, also out of a running match: people stay, bots go. Called again while open it changes mode and map and keeps people, votes and countdown; the same map as last time is not set again, so a page may call it whenever it opens. |
| `set_lobby_ready(id, ready)` | `send_lobby_ready(ready)` | does nothing any more, and does no harm |
| `vote_lobby_map(id, map)` | `send_lobby_vote(map)` | a map of the rotation; `""` takes the vote back |
| `set_lobby_config(mode, map)` | `send_lobby_config(mode, map)` | leader only, until `LOBBY_FAST_SEC` are left; `""` leaves one as it is |
| `start_lobby_countdown(seconds = LOBBY_FAST_SEC)` | `send_lobby_start()` | leader only; cuts the wait down to that, never makes it longer |
| `lobby_map() -> String` | | what would be played now: most votes, a draw goes to `map_id` |
| `next_rotation_map() -> String` | | the one after the map played last |
| `receive_lobby_action(id, action, args)` | | what a guest asked: `"ready"` [bool], `"vote"` [map], `"config"` [mode, map], `"start"` []. Anything else is ignored. |
| | `receive_lobby(state)` (in `MatchManager`) | guest: the host's word |

`NetManager.send_lobby_...` works the same for a guest, a host and somebody offline: the interface needs only those.

- The first one in starts `LOBBY_AUTO_SEC` (20 s), also a player who hosts alone; when the last one leaves they stop.
- At zero the host calls `start_match(mode, lobby_map())`. After the match the lobby opens again, `map_id` one further in the
  rotation, votes gone, everybody still connected, and the seconds run again.
- `start_match()` starts at once as ever. A lobby only opens through `enter_lobby()` or `--server --lobby`.
- `stop_match()` closes it (`idle`). So does whoever stops hosting, and, on a machine alone, leaving its page: it would
  start a match over whatever is open by then.

RPCs in `NetManager`: `_class(idx, class)` and `_lobby_action(action, args)` guest to host, `_lobby(state)` host to guests.
**They change the numbering of the others, so this needs a new `config/version`**, or an older game joins and misunderstands.

---

## 6. Accounts

### Client: `AccountManager`

| | |
| --- | --- |
| `server_url` | `https://api.wingshot.online`, or `WINGSHOT_API_URL` |
| signal `auth_changed(logged_in, username)` | only when it did change |
| signal `sync_finished(ok, msg)` | one for every `register`, `login`, `save_cloud`, `load_cloud`, and for each sync of its own. `msg` is short enough to show. |
| `register(name, password)`, `login(name, password)`, `logout()` | |
| `save_cloud()`, `load_cloud()` | bring machine and account together now |
| `is_logged_in() -> bool`, `current_username() -> String` | |
| `get_status() -> String` | `Signed out`, `Signing in`, `Pending`, `Syncing`, `Synced`, `Offline`, `Error: ...` |
| `export_bundle() -> Dictionary`, `import_bundle(bundle)` | |
| `begin()`, `settle_sec` | for tests: starts it without a window; seconds from a change to its upload (3) |

`msg` when not ok: the server's `error` below, `Offline`, `Not signed in`, `Unreadable save`, `Nothing is counted here`.

```
bundle = {profile: MatchManager.profile,
          settings: {GameConfig field: value},                       all but the ones of the machine: graphics_quality,
                                                                     render_scale, detail_density, upscaler, fsr_sharpness, fps_limit
          ui_prefs: {operators: {side: id}, crosshair, reticles, reduce_motion,
                     keys: {action: ["key", physical keycode] | ["mouse", button]}}}   only keys that were changed
```
It travels as `JSON.from_native(bundle)`, so whole numbers as keys and colours come back as they were. A new career is 3.5 KB,
one with everything 10 KB. `import_bundle` takes what the game knows and what has the right type; the rest is ignored. A new
key in `new_profile()`, `GameConfig` or `UIPrefs`' crosshair and reticles goes along by itself.

Kept in `user://wingshot_account.cfg` (readable by its owner only): `[account] username, token, server_url`, never the password;
`[local] owner, aside, unsaved, seen`. The token is only sent to the server that gave it.

How the two sides become one, at the start of the game, at sign-in, and three seconds after a saved match or setting:

1. Nobody saved elsewhere since: what is new here goes up.
2. Somebody did, and nothing is new here: it comes down.
3. Both: **one of the two is kept whole**, the one with more prestige, then XP, then kills.
4. First sign-in on a machine that was played without an account: that career goes into the account if the account has none.
   Otherwise it steps aside and comes back at logout.
5. Another player signs in on the same machine: they get their own career. What the first had not sent yet waits for them.
6. No line, or no server: play goes on, the change is remembered, the next occasion sends it. Nothing in the game waits.
7. The session has ended: signed out, with `Sign in again`. Nothing is lost.

An account's name becomes the callsign (`GameConfig.player_name`) when none was chosen.

### Server

`HOST=127.0.0.1 PORT=8787 DB_PATH=wingshot-accounts.db python3 tools/accounts/server.py`. Python 3 and SQLite, nothing to install.

| call | in | out |
| --- | --- | --- |
| `GET /api/health` | | 200 `{ok}` |
| `POST /api/register` | `{username, password}` | 201 `{ok, username, token, data: {}}`; 400 name or password; 409 `Name taken` |
| `POST /api/login` | `{username, password}` | 200 `{ok, username, token, data}`; 401 `Wrong name or password` |
| `GET /api/me` | Bearer | 200 `{ok, username, data, updated_at}` |
| `PUT /api/save` | Bearer, `{data: object}` | 200 `{ok, updated_at}`; 413 over 128 KB |
| `POST /api/logout` | Bearer | 200 `{ok}` |

Every refusal is `{ok: false, error}`. Bearer calls: 401 `Sign in again`. Register and login together: ten a minute per address,
then 429 with `Retry-After` (`Too many tries, wait a minute`). Name: `^[A-Za-z0-9_-]{3,18}$`, unique whatever its case. Password: 6
characters or more. `updated_at`: Unix seconds, 0 = never saved, and different after every save, so it serves as a version.
A session nobody has used for 180 days is gone.

Tables: `users(id, username, salt, hash, data, updated_at)`, scrypt with 16 random bytes; `sessions(token, user_id, used_at)`,
the SHA-256 of the token.

**Not deployed.** When it is: the steps are at the top of `wingshot-accounts.service`. A proxy brings the TLS and must put the
player's address last in `X-Forwarded-For`, or everybody shares one limit. The database file is the backup to make. There is no
password reset and no deleting of an account except by hand in SQLite.

---

## 7. For the merge

`stage` (`159584c`), `ws/arms` (`07fec54`) and `ws/ui` merge without a conflict, and their tests and these pass together. After that, by
hand. The two lines of `PlayerController`, the mounting in `_swap()` and the Butterfly's rows in `WeaponDB` were tried in a throwaway
merge; the rest was not.

**Files this branch may not touch** (line numbers of `stage`)

`PlayerController.gd` 374, so that the Tactical Laser kicks the view too, not only the weapon:
```gdscript
var kick := Feel.RECOIL_VIEW * (Feel.RECOIL_AIMED if ads_progress > 0.8 else 1.0)
# becomes
var kick := Feel.RECOIL_VIEW * (Feel.RECOIL_AIMED if ads_progress > 0.8 else 1.0) * float(MatchManager.spec_of(combatant_id, weapon_id).get("recoil_mult", 1.0))
```
`PlayerController.gd` 889, so that the HUD knows the size of the magazine:
```gdscript
"ammo_max": spec["mag_size"],
# becomes
"ammo_max": MatchManager.spec_of(MatchManager.watched_id if MatchManager.watched_id != "" else combatant_id, wid)["mag_size"],
```
The first-person reload and draw need nothing: `ViewmodelRig` asks `spec_of` itself. The bodies of the **other** players still reload
and draw in the plain weapon's time (`Avatar.gd` 329 and 511 read `gun.spec`), so with Sleight their reload is cut short on screen.
The match is not affected.

**Attachments on the model** (`ws/arms`): in `ViewmodelRig._swap()`, after `SkinCatalog.apply_skin(...)`, so that the paint stays off them:
```gdscript
var on: Dictionary = _spec.get("attachments", {})
AttachVisuals.mount(self, on.values().filter(func(p: String) -> bool: return p != ""))
```
That is enough for a class put on before the gun comes out. One changed with the gun in hand needs it again, for example on
`MatchManager.state_changed` if `on` is no longer what was mounted.

**Butterfly** (`ws/arms`): `Butterfly.SPEC` into `WeaponDB.WEAPONS`, `Butterfly.VIEW` into `WeaponDB.VIEW`, a row in `WeaponDB.MASTERY`, and
`ButterflyMoves` in `ViewmodelRig` (see `HANDOFF-arms-wave3.md`). From then on `LoadoutDB.blade()` puts it in the hand; until then such a
class holds the Karambit. It also joins the packs then. Classes and locks work with it; two older checks want something:
- `test_ui.gd`: `UI.weapon_pic` looks for `assets/icons/weapon-butterfly.png` (and `-gilt`, `-ember`); the arms branch has them in
  `assets/ui/weapons/butterfly*.png`.
- `test_arsenal.gd` 25 expects one blade.

Still to be made to mean any blade: the comparisons with `"knife"` in `PlayerController.gd` 572, 579, 584, `BotController.gd` 136 and
`AudioManager.gd` 526, 527, 548 (of `stage`). `is_butterfly_unlocked` counts kills with `"knife"` only.

**Version**: raise `config/version` (see the RPCs in 5).

## 8. Good to know

- Careers from before wave 2 start at level 1 with one field pack. Their mastery counts, so attachments may be open already.
- The first class has Sleight and Tracker, so everybody reloads and draws faster than the numbers in `WeaponDB` from the start.
- The Virote holds one bolt: Extended Mag does nothing for it, Fast Mag only helps.
- With accounts, a game that does not know a key of the profile drops it when it uploads. Both machines need the new version.

## 9. Tests

```
python3 -m unittest tools/accounts/test_server.py      the server
bash tests/run.sh --only test_account.gd                the client against the real server, in a temporary user folder
bash tests/run.sh --only test_progression.gd            XP, levels, packs, prestige, unlocks
bash tests/run.sh --only test_loadouts_perks.gd         sums, locks, packs, paint, classes and perks in all modes
bash tests/run.sh --only test_lobby.gd                  the lobby, the last one with two games over the network
bash tests/run.sh --only test_mythic.gd                 the Mythic tier, the Prestige Vault, universal skins, trails, banners
```
Tests share the user folder of whoever runs them. None of these writes the real career, settings or account, or calls the
real server; keep it so.
