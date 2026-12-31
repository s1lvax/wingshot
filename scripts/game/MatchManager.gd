extends Node
## The match: every rule of Search and Destroy and Free for All, the economy, the bomb, grenades, streaks, and
## the simulation of every player. Ported from the browser game's server (gameRoom.ts).
##
## On the host (or offline) this is the authority: it steps every player 60 times a second from their inputs
## (keys for the local player, a brain for a bot, the network for a remote player). On a client it only predicts
## the local player and shows what the host sends. Everything the interface, the characters and the effects need
## is in docs/GAME-API.md: signals below, and plain state in `combatants`, `bomb`, `grenades`.

# ---- Signals (the same ones fire on the host and on every client) ----
signal state_changed
signal match_started(mode: String, map_id: String)
signal round_started(round_num: int)
signal phase_changed(phase: String)
signal announcement(title: String, subtitle: String, accent: String)
signal kill_logged(entry: Dictionary)
signal bomb_state_changed(state: String, pos: Vector3, site: String, time_left: float)
signal weapon_picked_up(id: String, weapon_id: String)
signal match_ended(winner: String, summary: Array)
signal spawned(id: String)
signal spawn_facing(yaw: float) # just before the local player's own `spawned`: where they look (their machine decides that)
signal shot_fired(shooter_id: String, weapon_id: String, from: Vector3, to: Vector3, info: Dictionary)
signal player_hit(victim_id: String, attacker_id: String, amount: int, zone: String, dir: Vector3, killed: bool, weapon_id: String)
signal hit_confirmed(target_id: String, damage: int, killed: bool, style: Dictionary)
signal money_changed(id: String, amount: int, reason: String)
signal buy_result(ok: bool, item: String, msg: String)
signal grenade_thrown(grenade_id: int, type: String, owner_id: String, pos: Vector3)
signal grenade_bounced(grenade_id: int, pos: Vector3, speed: float)
signal explosion(type: String, pos: Vector3, radius: float)
## A molly's fire: the patches of ground burning now and for how long. Empty `cells` means it is out.
signal fire_updated(grenade_id: int, cells: PackedVector3Array, seconds_left: float)
signal streak_used(id: String, streak: String)
signal player_joined(id: String)
signal player_left(id: String)
# Kept from the first build, for the local player only
signal local_player_died(killer_name: String, weapon_name: String, distance_m: float, killer_pos: Vector3, tags: Array)
signal local_player_respawn_requested
## Someone pulled the trigger on an empty weapon with nothing left to load (heard, not networked).
## Ideas round (docs/GAME-API.md, "The approved ideas"). Sent to every client unless said otherwise.
signal local_player_hit(info: Dictionary)             # the victim only: {attacker_id, amount, zone, headshot, wallbang, from}
signal wind_changed(wind: Vector3)                    # once a round: direction times metres a second
signal map_changed(what: String, on: bool)            # "fog" or "tide" starts (or is cleared by a new match)
signal zone_scorched(zone: int)                       # a burnable patch has burned out for the round
signal birds_flushed(perch: int, pos: Vector3, by_id: String)
signal birds_returned(perch: int)
signal bullet_landed(shooter_id: String, weapon_id: String, pos: Vector3, info: Dictionary) # a round that flew has stopped
signal bolt_stuck(shooter_id: String, pos: Vector3, dir: Vector3, normal: Vector3, look: String) # a crossbow's bolt is in a wall and stays there
signal playback_started(kind: String, watch_id: String) # this machine only: "killcam" or "final"
signal playback_ended(kind: String)
signal playback_event(sig: String, args: Array)       # this machine only: one of REPLAYED happens again in a playback
signal killcam_in(seconds: float, kill: Dictionary)   # the local player has just died; 0 = no killcam will follow
signal killcam_cancelled                              # this machine only: the pending local killcam was skipped
signal outro_step(step: String, seconds: float, info: Dictionary) # how a round or a match goes out: see `outro`
signal throw_started(id: String, type: String) # the arm goes forward; the throwable leaves the hand THROW_RELEASE_SEC later
signal heavy_started(id: String) # the knife's right click: the arm goes back; `shot_fired` with `info.heavy` when the blade lands
signal chain_kept(id: String, kind: String, speed: float) # host and offline only: a movement chain made in time
signal dry_fired(id: String)
signal medal_earned(id: String, player: String)       # everyone hears it; `player` is the combatant id. Ids: MEDALS
signal profile_saved                                   # this machine only: the local profile was written (AccountManager)
signal lobby_changed(state: Dictionary)                # `lobby_state`, host and guests alike
signal team_order_issued(sender_id: String, team: String, order: String)
signal chat_received(sender_id: String, sender_name: String, team: String, scope: String, text: String)
signal milestone_reached(tier: int, player: String)   # `tier` is the kills in ONE life: 5, 10 ... 30 (MILESTONES), then 31 for each one more; again in the next life
## Feet leaving and meeting the ground, for anything that wants to move with them (arms, bodies). `impact` is the
## speed the feet came down at in m/s: about 8 for a plain jump, 14 for a full boost jump. Fired on the machine that
## simulates the player (the host for everyone, a client for its own player), not sent over the network.
signal player_jumped(id: String)
signal player_landed(id: String, impact: float)

const TICK := MoveSim.TICK
const PLANT_TIME_SEC := 3.2
const DEFUSE_TIME_NORMAL := 5.5
const DEFUSE_TIME_KIT := 3.5
## How a round or a match goes out, in seconds a step, the same on every machine: play goes on in your own view while it
## fades to grey, the grey holds with the result, the final killcam, the scoreboard. `blast` comes first only when the
## bomb went off, `replay` only when a kill ended it. Where it is now: `outro`.
const OUTRO_SEC := {"blast": 2.5, "fade": 2.0, "result": 1.5, "replay": 7.1, "board": 4.0}
const MATCH_END_SEC := 14.0
const FFA_BOT_RESPAWN_SEC := 2.0
const FFA_MAX_RESPAWN_SEC := 11.0
const FFA_SPAWN_SHIELD_SEC := 1.5
## A shot is judged against where its target was at most this far back.
const MAX_REWIND_TICKS := 30
const BEHIND_COS := 0.5 # behind somebody: looking the way they face, within 60 degrees
const HISTORY := 64
# Kept names from the first build
const ROUNDS_TO_WIN := 7
const BUY_TIME_SEC := 20.0
const LIVE_TIME_SEC := 135.0
const BOMB_FUSE_SEC := 40.0

const BOT_NAMES: Array[String] = ["Vex", "Dusk", "Spectre", "Nova", "Razor", "Cipher", "Echo", "Volt",
	"Aegis", "Warden", "Valkyrie", "Bastion", "Blitz", "Orion", "Apex", "Titan"]
const BOT_PREFIXES: Array[String] = [
	"Arctic", "Ash", "Blank", "Brick", "Brisk", "Chill", "Cobalt", "Crisp",
	"Cyber", "Drift", "Dusk", "Frost", "Gale", "Glitch", "Grid", "Haze",
	"Hyper", "Iron", "Jet", "Kilo", "Lunar", "Moss", "Neon", "Night",
	"North", "Null", "Pixel", "Pulse", "Quick", "Quiet", "Rift", "Rust",
	"Slate", "Solar", "Spark", "Static", "Storm", "Swift", "Turbo", "Zero",
]
const BOT_NOUNS: Array[String] = [
	"Badger", "Bandit", "Byte", "Comet", "Coyote", "Crow", "Fox", "Gear",
	"Hawk", "Jackal", "Koi", "Lynx", "Moth", "Nomad", "Otter", "Owl",
	"Panda", "Pike", "Pilot", "Pine", "Puma", "Rider", "Ridge", "Rook",
	"Rover", "Runner", "Shark", "Signal", "Sleet", "Spire", "Stag", "Strider",
	"Surge", "Tiger", "Viper", "Wasp", "Wave", "Wolf", "Wren", "Zebra",
]
const BOT_HANDLES: Array[String] = [
	"kuro", "milo", "n1ko", "vexo", "zayn", "kael", "ryze", "sola", "finn", "tako",
	"luka", "noxa", "sova", "jynx", "kaze", "yumi", "remi", "enzo", "tomas", "diogo",
	"martim", "tiago", "pedro", "miguel", "andre", "nuno", "bruno", "ines", "joao", "gabi",
	"duda", "lucas", "sara", "clara", "hugo", "marco", "davi", "nico", "sami", "theo",
	"axel", "kian", "noah", "liam", "mateo", "dante", "renzo", "tobi", "yuri", "soren",
	"valen", "koda", "zora", "mira", "aria", "kyra", "tessa", "jade", "ruby", "mila",
	"maya", "nina", "lana", "rafa", "kiko", "duarte", "vasco", "afonso", "simao", "fabi",
	"alex", "miki", "paco", "biel", "caio", "igor", "ivan", "olaf", "emil", "erik",
	"oskar", "filip", "janek", "tomek", "matej", "vini", "dani", "seba", "toni", "rory",
]
const BOT_REAL_TAGS: Array[String] = [
	"coldbrew", "cafecito", "pastel_nata", "francesinha", "ping999", "zero_sleep", "aim_diff",
	"just_vibin", "head_empty", "missed_again", "click_heads", "whiff_king", "touch_grass",
	"afk_brb", "low_sens", "dpi800", "need_coffee", "midnight_tea", "spicy_ramen", "soft_aim",
	"fast_hands", "oops_my_bad", "watch_mid", "rush_b_pls", "no_eco", "gg_next", "flick_shot",
	"slide_cancel", "cloud_nine", "crispy_fries", "lucky_duck", "tiny_cactus", "cosmic_bean",
	"frost_byte", "lunar_moth", "velvet_rain", "waffle_god", "sleepy_kuro", "no_scope_tim",
	"churrasco", "bacalhau_pt", "sumol_ice", "tuga_aim", "lx_drift", "porto_rain", "tejo_wind",
	"not_a_smurf", "warm_up_pls", "carry_me", "only_headies", "lagging_irl", "my_bad_bro",
	"one_more_gm", "alt_tabbed", "mouse_broke", "desk_slam", "eco_warrior", "save_awp",
	"drop_pls", "clutch_or_k", "plant_fast", "defuse_kit", "smoke_mid", "flash_out",
	"peeking_mid", "hold_angle", "swing_now", "trade_me", "ez_round", "nice_try", "nt_boys",
	"sry_lag", "wifi_gamer", "toast_pc", "potato_aim", "cracked_kid", "tryhard_pt",
	"chill_vibes", "late_night", "insomnia_x", "breadstick", "tofu_boy", "mango_loko",
	"iced_latte", "matcha_gg",
]
const BOT_HANDLE_PREFIXES: Array[String] = ["its", "not", "im", "real_", "lil_", "just_", "hey_", "x"]
const BOT_HANDLE_SUFFIXES: Array[String] = ["_fps", "_pt", "_eu", "_tv", ".gg", ".exe", "_x", "_", "2k", "77", "99", "04", "07", "13", "21", "01", "88", "05"]
const BOT_ROLES: Array[String] = ["site_a", "site_b", "mid", "site_a", "site_b"]
const TEAM_ORDERS: Array[Dictionary] = [
	{"id": "go_a", "label": "GO A", "ack": "Moving A"},
	{"id": "go_b", "label": "GO B", "ack": "Moving B"},
	{"id": "mid", "label": "TAKE MID", "ack": "Taking mid"},
	{"id": "follow", "label": "FOLLOW ME", "ack": "On your six"},
	{"id": "hold", "label": "HOLD", "ack": "Holding position"},
	{"id": "eco", "label": "ECO", "ack": "Saving money"},
	{"id": "half_buy", "label": "HALF BUY", "ack": "Half buying"},
	{"id": "full_buy", "label": "FULL BUY", "ack": "Full buying"},
]
const TEAM_ORDER_IDS: Array[String] = ["go_a", "go_b", "mid", "follow", "hold", "eco", "half_buy", "full_buy"]
const ECO_ORDER_IDS: Array[String] = ["eco", "half_buy", "full_buy"]
var team_orders: Dictionary = {} # team -> {"order", "by", "tick"}
var team_eco_orders: Dictionary = {} # team -> {"order", "by", "tick"}

static func random_bot_name(used: Array[String]) -> String:
	var taken := {"admin": true, "moderator": true, "system": true}
	for u: String in used:
		taken[u.to_lower()] = true
	var domains := ["gg", "pt", "eu", "fps", "ttv"]
	for _try in 80:
		var cand := ""
		var style := randi() % 20
		if style < 7:
			cand = BOT_REAL_TAGS[randi() % BOT_REAL_TAGS.size()]
			if randi() % 4 == 0:
				var num := str(randi_range(1, 99))
				if cand.length() + num.length() <= 16:
					cand += num
		elif style < 16:
			var h: String = BOT_HANDLES[randi() % BOT_HANDLES.size()]
			match randi() % 6:
				0: cand = h.capitalize() if randi() % 2 == 0 else h
				1: cand = h + BOT_HANDLE_SUFFIXES[randi() % BOT_HANDLE_SUFFIXES.size()]
				2:
					var pre: String = BOT_HANDLE_PREFIXES[randi() % BOT_HANDLE_PREFIXES.size()]
					cand = (pre + h.capitalize()) if pre == "x" else (pre + h)
				3: cand = "%s%d" % [h, randi_range(2, 99)]
				4: cand = "%s_%s" % [h, BOT_NOUNS[randi() % BOT_NOUNS.size()].to_lower()]
				_: cand = "%s.%s" % [h, domains[randi() % domains.size()]]
		else:
			var p: String = BOT_PREFIXES[randi() % BOT_PREFIXES.size()]
			var n: String = BOT_NOUNS[randi() % BOT_NOUNS.size()]
			if randi() % 2 == 0:
				cand = "%s%s%d" % [p, n, randi_range(10, 99)] if randi() % 3 == 0 else "%s%s" % [p, n]
			else:
				cand = "%s_%s" % [p.to_lower(), n.to_lower()]
		if cand.length() < 4 or cand.length() > 16:
			continue
		var low := cand.to_lower()
		if low.contains("bot") or taken.has(low):
			continue
		return cand
	for base: String in BOT_HANDLES:
		for k in range(10, 1000):
			var fallback := "%s%d" % [base, k]
			if fallback.length() >= 4 and fallback.length() <= 16 and not fallback.to_lower().contains("bot") and not taken.has(fallback.to_lower()):
				return fallback
	return "kuro%d" % randi_range(100, 999)

func issue_team_order(sender_id: String, order: String) -> bool:
	if not active or (mode != "snd" and not tutorial) or not (phase in ["buy", "live", "bomb_planted"]) or not (order in TEAM_ORDER_IDS):
		return false
	var c: Dictionary = combatants.get(sender_id, {})
	if c.is_empty() or not c["alive"]:
		return false
	if not authority:
		NetManager.send_team_order(order)
		return true
	var team: String = c["team"]
	if order in ECO_ORDER_IDS:
		team_eco_orders[team] = {"order": order, "by": sender_id, "tick": tick}
		if phase == "buy":
			_reapply_bot_buys(team, order)
		_emit("team_order_issued", [sender_id, team, order])
		state_changed.emit()
		return true
	team_orders[team] = {"order": order, "by": sender_id, "tick": tick}
	BotBrain.apply_team_order(self, team, order, sender_id)
	_emit("team_order_issued", [sender_id, team, order])
	return true

## Rules of the match being played. Change through start_match(mode, map, {key: value}).
var config := {
	"mode": "snd", "map_id": "ribeira", "rounds_to_win": 7, "max_per_team": 5, "fill_bots": true,
	"coop": false, "coop_friendly_bots": true,
	"bot_difficulty": "easy", "buy_time": BUY_TIME_SEC, "round_time": LIVE_TIME_SEC, "bomb_fuse": 40.0, "friendly_fire": false,
	"ffa_players": 15, "ffa_kills": 40, "ffa_prep_time": 15.0, "oitc_lives": 3, "oitc_time": 300.0,
	"fog_after_sec": 300.0, "fog_roll_sec": 60.0, "fog_sight_m": 75.0, "tide_wins_left": 2, "tide_kills_left": 6, "replay": true,
	"zone_after_sec": 480.0, "zone_close_sec": 180.0, "zone_final_radius": 12.5, "zone_dps": 8.0,
	# Free play: what the bots do ("none", "targets" that stand still, "moving" that walk about, "fighting") and
	# how many (0 to 9); where the player comes back after dying: "here" (where they fell) or "spawn"
	"freeplay_bots": "none", "freeplay_bot_count": 3, "freeplay_respawn": "here",
}

## True on the host and offline: this machine decides. False on a client.
var authority: bool = true
## False when something else calls step() (tests).
var auto_tick: bool = true
## A server with no player of its own.
var dedicated: bool = false

var active: bool = false
var mode: String = "snd"
## The training course is on (TutorialFlow): `mode` is "freeplay" then, and every rule is free play's.
var tutorial: bool = false
var map_id: String = "ribeira"
var map: MapData
var phase: String = "lobby" # lobby, buy, live, bomb_planted, round_end, match_end
var phase_timer: float = 0.0
var round_number: int = 0
var score_attack: int = 0
var score_defense: int = 0
var loss_streak_attack: int = 0
var loss_streak_defense: int = 0
var last_round_winner: String = ""
var last_round_reason: String = ""
var match_winner: String = ""
var tick: int = 0
## Seconds left of each side's shared streaks: intel["attack"]["kite"], intel["defense"]["emp"] ...
var intel := {"attack": {"kite": 0.0, "emp": 0.0}, "defense": {"kite": 0.0, "emp": 0.0}, "ffa": {"kite": 0.0, "emp": 0.0}}
var _last_bomb_carrier: String = ""
## status: carried, dropped, planted, defused, exploded, none
var bomb := {"status": "none", "pos": Vector3.ZERO, "carrier_id": "", "site": "", "fuse": 0.0, "fuse_total": 40.0, "defuse_progress": 0.0, "defuser_id": ""}
## Every player in the match by id: see docs/GAME-API.md for the keys.
var combatants: Dictionary = {}
## Thrown grenades and smoke clouds: {"id", "type", "owner", "team", "pos", "vel", "resting", "remaining", "active", "radius"}
var grenades: Array[Dictionary] = []
## Ground on fire right now, by grenade id: {"cells": PackedVector3Array, "remaining": seconds}. Same on host and client.
var fires: Dictionary = {}
var kill_feed: Array[Dictionary] = []
var chat_log: Array[Dictionary] = []
var lobby_teams: Dictionary = {} # id -> "attack" | "defense"
var local_id: String = "p1"

# ---- Ideas round: what the others read (docs/GAME-API.md, "The approved ideas")
## Modes this build plays.
const MODES: Array[String] = ["snd", "ffa", "oitc", "freeplay"]
## This round's wind: direction times speed (m/s). Smoke drifts down it; LIGHT moves what it moves by it.
var wind := Vector3.ZERO
## Ribeira's changes, each 0 (not yet) to 1 (fully in): river fog on the lower streets, the tide on the quay.
var map_state := {"fog": 0.0, "tide": 0.0}
## The closing safe area of a long free for all.
var safe_zone := {"active": false, "center": Vector3.ZERO, "radius": 0.0, "start_radius": 0.0, "final_radius": 12.5, "closes_in": 0.0}
var _live_t := 0.0
## Perches whose birds are in the air: perch index -> seconds until they are back.
var birds: Dictionary = {}
## Burnable patches burned out this round (indexes into map.burn_zones).
var scorched: Array[int] = []
const WIND_SPEED := 0.6          # m/s: how fast smoke drifts down the wind
const SMOKE_OPEN_THIN := 0.25    # in the open a smoke thins this much faster (12 s instead of 15), in an alley not at all
const BURN_ZONE_SPREAD_SEC := 0.15 # fire crosses dry growth a cell every this long (half the usual)
const BURN_ZONE_EXTRA_SEC := 3.0
const BURN_ZONE_CELLS := 40
const BIRDS_RADIUS_M := 10.0
const BIRDS_BACK_SEC := 20.0
## Rounds in the air: {id, owner, weapon, pos, vel, from, ...}. The host's decide; a client flies its own from `shot_fired`
## for the eye only, until `bullet_landed` says where they really stopped.
const PICKUP_TIME_SEC := 0.45
const PICKUP_RANGE_M := 2.4
const PICKUP_MAX_DROPS := 16
const PICKUP_FFA_TTL := 45.0
var dropped_weapons: Array[Dictionary] = []
var _round_last_kill: Dictionary = {}
var bullets: Array[Dictionary] = []
## How the round (or the match) is going out: `step` of OUTRO_SEC or "" outside it, `t` of its `seconds` gone, and `info`:
## who won, why, and the kill that ended it (docs/GAME-API.md). The same on the host and on every client.
var outro := {"step": "", "t": 0.0, "seconds": 0.0, "info": {}}
var _fog_on := false
var _tide_on := false
## Playback of what this machine saw a moment ago (your killcam, the final-kill replay). While `active`,
## shown(id) and get_view_pos(id) give the recorded players and the camera looks through `watch_id`.
var playback := {"active": false, "kind": "", "watch_id": "", "t": 0.0, "duration": 0.0, "speed": 1.0}
## Whose eyes the local camera is behind right now ("" = the player's own). Set by PlayerController.
var watched_id: String = ""
## The bullet cam (BulletCam.gd): the camera has left the killer's eyes and goes along with the round that decided it.
var bullet_cam_active: bool = false
## What a playback runs at instead of its own speed; under 0 = its own.
var playback_speed_override: float = -1.0
## The second of a playback it does not go past: nobody falls before the round the camera rides with has got there.
var playback_hold_t: float = INF
## Asked once when the last kill comes up again: (match_over, playback.shot, mode) -> does this one get the bullet cam?
## BulletCam answers. Where there is none (a server, most tests) every final killcam is the plain one.
var bullet_cam_takes: Callable
## The local player's profile (mastery and career), kept in user://wingshot_profile.cfg.
var profile: Dictionary = {}
var profile_path := "" # "" = nothing is counted or saved (tests, servers, automated runs)
var _life_tricks := 0
var _match_stats := {} # what the local player has done in this match, for its XP (Progression.award_match_xp)
var _match_saved_deaths := 0
var _match_saved_assists := 0
## Tracker: enemies the local player has just hit -> seconds they still show through walls. See reveals().
var reveal_timers := {}
const MEDALS: Array[String] = ["one_shot", "headshot", "wallbang", "airborne", "longshot", "noscope", "quickscope", "double", "triple",
	"through_smoke", "wallrun_kill", "first_blood", "clutch"]
const MILESTONES := {5: "Fledgling", 10: "Talon", 15: "Raptor", 20: "Stoop", 25: "Apex", 30: "Wingshot", 31: "Unstoppable"} # (31: and every kill after it)
const LONGSHOT_MEDAL_M := 60.0
const MULTI_KILL_SEC := 4.5
## Host: what the medals need to remember for the round. blood: first kill made; clutch: {team: id left alone against two or
## more}; multi: {id: [kills in a row, tick of the last]}.
var _medal := {"blood": false, "clutch": {}, "multi": {}}
var attack_target_site: String = "A"

## Called once a tick for the local player's keys. Set by the player controller: func() -> MoveInput.
var local_input_provider: Callable = Callable()

# Kept names from the first build (read only)
var bomb_state: String:
	get: return bomb["status"]
var bomb_carrier_id: String:
	get: return bomb["carrier_id"]
var bomb_position: Vector3:
	get: return bomb["pos"]
var bomb_site_name: String:
	get: return bomb["site"]
var bomb_timer: float:
	get: return bomb["fuse"]

var _bodies: Dictionary = {}   # id -> MoveBody
var _priv: Dictionary = {}     # id -> what only the simulation needs
var _prev_pos: Dictionary = {} # id -> Vector3 at the tick before, for drawing between ticks
var _acc: float = 0.0
var _phys_usec: int = 0
var _halftime_swapped: bool = false
var _seq: int = 1
var _roster_dirty: bool = true
var _members_rev: int = 0

# Client side
var _pending: Array[MoveInput] = []       # own inputs the host has not answered yet
var _snap_buf: Array[Dictionary] = []     # last snapshots, for drawing other players a little in the past
var _tick_offset: float = 0.0             # host tick minus local tick clock
var _have_offset: bool = false
var _view_offset := Vector3.ZERO          # what is left of a correction, eased out
var _local_seq: int = 0
var _replaying: bool = false
var _last_local_input: MoveInput
## Client: how far the last correction from the host moved the local player (metres), and the worst seen.
var last_correction: float = 0.0
var worst_correction: float = 0.0
var corrections: int = 0
## Client: times the host moved the local player outright (spawns, a new round).
var teleports: int = 0
const INTERP_TICKS := 6.0

func _ready() -> void:
	process_physics_priority = -10
	map = MapData.load_map(map_id)
	AudioManager.wire(self)
	for sig: String in ["shot_fired"] + REPLAYED:
		connect(sig, func(...args: Array) -> void: _record_event(sig, args)) # the sound of everything below

# ---------------------------------------------------------------------------------------------
# Starting and stopping
# ---------------------------------------------------------------------------------------------

## Starts a match on this machine (host or offline). `opts` overrides entries of `config`.
static func maps_for_mode(p_mode: String) -> Array:
	return ["ribeira", "aftermath"] if p_mode == "snd" else ["ribeira", "freight", "sandgate", "aftermath"]

func start_match(p_mode: String, p_map_id: String, opts: Dictionary = {}) -> void:
	if not authority:
		return
	tutorial = p_mode == "tutorial" and not dedicated and human_count() <= 1
	if p_mode == "tutorial":
		p_mode = "freeplay"
		p_map_id = "ribeira"
		opts = opts.merged({"freeplay_bots": "none", "freeplay_respawn": "here"})
	config["mode"] = p_mode if MODES.has(p_mode) else "snd"
	if not opts.has("bot_difficulty") and not dedicated: # (a server keeps its --difficulty)
		config["bot_difficulty"] = GameConfig.bot_difficulty
	for k: String in opts.keys():
		config[k] = opts[k]
	mode = config["mode"]
	if mode == "snd" and not p_map_id in maps_for_mode(mode):
		p_map_id = "ribeira"
	config["map_id"] = p_map_id
	map_id = p_map_id
	map = MapData.load_map(map_id)
	active = true
	score_attack = 0
	score_defense = 0
	loss_streak_attack = 0
	loss_streak_defense = 0
	round_number = 0
	_halftime_swapped = false
	_last_bomb_carrier = ""
	match_winner = ""
	kill_feed.clear()
	grenades.clear()
	dropped_weapons.clear()
	_round_last_kill = {}
	team_orders.clear()
	team_eco_orders.clear()
	for id: String in combatants.keys():
		if combatants[id]["is_bot"]:
			_erase(id)
	if not dedicated and not combatants.has(local_id):
		add_human(local_id, GameConfig.player_name, 1)
	if not dedicated:
		set_look(local_id, GameConfig.look())
	var coop_atk := 0
	for id: String in combatants.keys():
		var c: Dictionary = combatants[id]
		_reset_for_new_half(c)
		c["kills"] = 0
		c["best_streak"] = 0
		c["score"] = 0
		c["lives"] = int(config["oitc_lives"]) if mode == "oitc" else 0
		c["deaths"] = 0
		c["assists"] = 0
		if is_ffa():
			c["team"] = "ffa"
		elif config.get("coop", false) and not c["is_bot"]:
			if coop_atk < int(config["max_per_team"]):
				c["team"] = "attack"
				coop_atk += 1
			else:
				c["team"] = "defense"
		elif c["team"] == "ffa":
			c["team"] = _pick_team("")
	_emit("match_started", [mode, map_id])
	if is_ffa():
		_start_free_for_all()
	elif mode == "freeplay":
		_start_free_play()
	else:
		_sync_bots()
		_start_next_round()
	if lobby_state["status"] != "idle":
		lobby_state["status"] = "in_match"
		_tell_lobby()
	_roster_dirty = true
	state_changed.emit()

func stop_match() -> void:
	if active:
		_flush_match_kda()
		save_profile()
		var acct := get_node_or_null("/root/AccountManager")
		if acct != null and acct.has_method("sync_now"):
			acct.sync_now()
	bullets.clear()
	stop_playback()
	_end_outro()
	_rec.clear()
	_rec_events.clear()
	_rec_shot_pose.clear()
	_died_at.clear()
	active = false
	tutorial = false
	phase = "lobby"
	combatants.clear()
	_bodies.clear()
	_priv.clear()
	_prev_pos.clear()
	grenades.clear()
	fires.clear()
	kill_feed.clear()
	chat_log.clear()
	lobby_teams.clear()
	reveal_timers.clear()
	team_orders.clear()
	team_eco_orders.clear()
	_match_stats = {}
	_match_saved_deaths = 0
	_match_saved_assists = 0
	_close_lobby()
	_pending.clear()
	_snap_buf.clear()
	_have_offset = false
	bomb["status"] = "none"
	state_changed.emit()

func _reset_to_lobby() -> void:
	if lobby_state["status"] != "idle":
		_open_lobby(mode, next_rotation_map())
		return
	phase = "lobby"
	round_number = 0
	grenades.clear()
	dropped_weapons.clear()
	_round_last_kill = {}
	for id: String in combatants.keys():
		if combatants[id]["is_bot"]:
			_erase(id)
	_roster_dirty = true
	_emit("phase_changed", [phase])
	if human_count() > (0 if dedicated else 1):
		# A private S&D rematch keeps the selected map. Voted lobbies rotate above.
		start_match(mode, map_id if mode == "snd" and not dedicated else next_rotation_map())

# ---------------------------------------------------------------------------------------------
# Players
# ---------------------------------------------------------------------------------------------

# --- The local profile: mastery and career (ideas 19 and 20) ---------------------------------------------------

## `count = false`: the saved numbers are there to read (menus), nothing is added or written.
func load_profile(path: String, count: bool = true) -> void:
	profile_path = path if count else ""
	profile = new_profile()
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		for k: String in profile.keys():
			profile[k] = cfg.get_value("profile", k, profile[k])
		LoadoutDB.ensure_classes(Progression.ensure(profile))

## A career that has not begun.
func new_profile() -> Dictionary:
	var p := {"mastery": {}, "longest_shot_m": 0.0, "fastest_quickscope_s": 0.0, "best_chain": 0, "headshots": 0, "noscopes": 0,
		"wallbangs": 0, "kills": 0, "kda_kills": 0, "deaths": 0, "assists": 0, "kills_by_weapon": {}, "matches": {}, "wins": {}, "time_played_s": 0.0,
		"medals": {}, "milestones": {}, "weapon_stats": {}, "unlock_all": false, "tutorial_done": false}
	LoadoutDB.ensure_classes(Progression.ensure(p))
	return p

func save_profile() -> void:
	if profile_path == "":
		return
	var cfg := ConfigFile.new()
	for k: String in profile.keys():
		cfg.set_value("profile", k, profile[k])
	cfg.save(profile_path)
	profile_saved.emit()

## A kill by the local player. A bot counts as a third towards mastery, as a whole kill everywhere else.
func _profile_kill(e: Dictionary) -> void:
	var w: String = e["weapon_id"]
	var tags: Array = e["tags"]
	for what: String in ["KILL"] + tags:
		_match_stats[what.to_lower()] = int(_match_stats.get(what.to_lower(), 0)) + 1
	if not WeaponDB.WEAPONS.has(w):
		return
	var counts := WeaponDB.BOT_KILL_SHARE if e.get("victim_bot", false) else 1.0
	profile["mastery"][w] = float(profile["mastery"].get(w, 0.0)) + counts
	var by_weapon: Dictionary = _match_stats.get_or_add("weapon_kills", {})
	by_weapon[w] = float(by_weapon.get(w, 0.0)) + counts
	profile["kills"] += 1
	profile["kda_kills"] = int(profile.get("kda_kills", 0)) + 1
	profile["kills_by_weapon"][w] = int(profile["kills_by_weapon"].get(w, 0)) + 1
	var all_ws: Dictionary = profile.get_or_add("weapon_stats", {})
	var ws: Dictionary = all_ws.get_or_add(w, {})
	var match_all_ws: Dictionary = _match_stats.get_or_add("weapon_stats", {})
	var mws: Dictionary = match_all_ws.get_or_add(w, {})
	var bump := func(stat: String) -> void:
		ws[stat] = int(ws.get(stat, 0)) + 1
		mws[stat] = int(mws.get(stat, 0)) + 1
	bump.call("kills")
	var midair := tags.has("MIDAIR")
	var wallrun := tags.has("WALLRUN")
	var slide := tags.has("SLIDE")
	if midair:
		bump.call("aerial")
	if wallrun:
		bump.call("wallrun")
	if midair or wallrun:
		bump.call("flying")
		_match_stats["flying"] = int(_match_stats.get("flying", 0)) + 1
	if slide:
		bump.call("slide")
	if not midair and not wallrun and not slide:
		bump.call("ground")
	if e["headshot"]:
		bump.call("headshot")
	if tags.has("QUICKSCOPE"):
		bump.call("quickscope")
	if tags.has("NOSCOPE"):
		bump.call("noscope")
	if tags.has("LONGSHOT"):
		bump.call("longshot")
	if tags.has("WALLBANG"):
		bump.call("wallbang")
	profile["headshots"] += 1 if e["headshot"] else 0
	profile["noscopes"] += 1 if tags.has("NOSCOPE") else 0
	profile["wallbangs"] += 1 if tags.has("WALLBANG") else 0
	if not _is_blade(w):
		profile["longest_shot_m"] = maxf(float(profile["longest_shot_m"]), float(e["distance"]))
	var qs: float = e.get("scope_s", 0.0)
	if tags.has("QUICKSCOPE") and qs > 0.0 and (float(profile["fastest_quickscope_s"]) <= 0.0 or qs < float(profile["fastest_quickscope_s"])):
		profile["fastest_quickscope_s"] = qs
	# Trick kills in a row in one life
	_life_tricks = _life_tricks + 1 if not tags.is_empty() else 0
	profile["best_chain"] = maxi(int(profile["best_chain"]), _life_tricks)

func _flush_match_kda() -> void:
	var me: Dictionary = combatants.get(local_id, {})
	if profile_path == "" or mode == "freeplay" or me.is_empty():
		return
	var d_now := int(me.get("deaths", 0))
	var a_now := int(me.get("assists", 0))
	var d_delta := maxi(0, d_now - _match_saved_deaths)
	var a_delta := maxi(0, a_now - _match_saved_assists)
	if d_delta > 0:
		profile["deaths"] = int(profile.get("deaths", 0)) + d_delta
	if a_delta > 0:
		profile["assists"] = int(profile.get("assists", 0)) + a_delta
	_match_saved_deaths = maxi(_match_saved_deaths, d_now)
	_match_saved_assists = maxi(_match_saved_assists, a_now)

func _profile_match(winner: String) -> void:
	var me: Dictionary = combatants.get(local_id, {})
	if profile_path == "" or mode == "freeplay" or me.is_empty():
		return
	profile["matches"][mode] = int(profile["matches"].get(mode, 0)) + 1
	_flush_match_kda()
	var won: bool = winner == (me["team"] if mode == "snd" else me["name"])
	if won:
		profile["wins"][mode] = int(profile["wins"].get(mode, 0)) + 1
	Progression.award_match_xp(profile, _match_stats.merged({"match_complete": 1, "match_win": int(won)}))
	_match_stats = {}
	save_profile()
	var acct := get_node_or_null("/root/AccountManager")
	if acct != null and acct.has_method("sync_now"):
		acct.sync_now()

const TUTORIAL_XP := 500

## The course is complete. Pays its XP the first time a counted profile gets here, and says how much that was.
func finish_tutorial() -> int:
	if not tutorial or profile_path == "" or profile.get("tutorial_done", false):
		return 0
	profile["tutorial_done"] = true
	Progression.award_xp(profile, TUTORIAL_XP, "tutorial")
	save_profile()
	var acct := get_node_or_null("/root/AccountManager")
	if acct != null and acct.has_method("sync_now"):
		acct.sync_now()
	return TUTORIAL_XP

## Everyone against everyone: free for all and one in the chamber
func is_ffa() -> bool:
	return mode == "ffa" or mode == "oitc"

func human_count() -> int:
	var n := 0
	for c: Dictionary in combatants.values():
		if not c["is_bot"]:
			n += 1
	return n

func team_ids(team: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in combatants.keys():
		if combatants[id]["team"] == team:
			out.append(id)
	return out

func _pick_team(preferred: String) -> String:
	if is_ffa():
		return "ffa"
	var atk := 0
	var def := 0
	for c: Dictionary in combatants.values():
		if not c["is_bot"]:
			if c["team"] == "attack": atk += 1
			elif c["team"] == "defense": def += 1
	var cap: int = config["max_per_team"]
	if config.get("coop", false):
		var human_side := "defense" if _halftime_swapped else "attack"
		if human_side == "attack" and atk < cap:
			return "attack"
		if human_side == "defense" and def < cap:
			return "defense"
		return "defense" if human_side == "attack" else "attack"
	if preferred == "attack" and atk < cap:
		return "attack"
	if preferred == "defense" and def < cap:
		return "defense"
	return "attack" if atk <= def else "defense"

func _make_combatant(id: String, cname: String, team: String, is_bot: bool, peer: int) -> Dictionary:
	var spec := WeaponDB.get_spec(WeaponDB.STARTER_WEAPON)
	var c := {
		"id": id, "name": cname, "team": team, "is_bot": is_bot, "peer": peer,
		"skin": "", "finishes": {}, # the operator ("" = the side's own), and weapon id -> finish or pack skin where it is not Carbon
		"attachments": {}, "perks": [], "melee": "knife", "skins": {}, # the class worn (docs/CONTRACT-wave2.md); replaced, never changed in place
		"mythic": {}, # {trail, kill, banner}: ids of MythicCatalog, only those that are on
		"alive": true, "hp": 100, "money": int(WeaponDB.ECONOMY["starting_money"]),
		"kills": 0, "deaths": 0, "assists": 0,
		"kill_streak": 0, "best_streak": 0, # kills in this life, and in the best life of the match
		"pos": Vector3.ZERO, "vel": Vector3.ZERO, "yaw": 0.0, "pitch": 0.0,
		"move_state": "grounded", "crouching": false, "boost": 100.0, "thrusting": false, "mantling": false,
		"wall_normal": Vector3.ZERO, "sprinting": false,
		"ads": false, "ads_progress": 0.0, "active_slot": "secondary",
		"primary_weapon": "", "secondary_weapon": WeaponDB.STARTER_WEAPON, "weapon": WeaponDB.STARTER_WEAPON,
		"ammo": int(spec["mag_size"]), "reserve": int(spec["reserve_max"]), "gun_slot": "secondary", "stowed": [0, 0],
		"reloading": false, "reload_progress": 0.0, "reload_stage": "", "charge": 0.0, # (0 to 1: a rail pistol's coils)
		"has_bomb": false, "planting": 0.0, "defusing": 0.0, "flash_blind": 0.0,
		"has_defuse_kit": false, "mollies": 0, "flashes": 0, "smokes": 0,
		"streak_score": 0, "streaks": [], "ready_streak": "", "active_streak": "", "overdrive": 0.0,
		"spawn_shield": 0.0, "respawn_timer": 0.0, "last_seq": 0,
		# ideas round
		"score": 0, "lives": 0, "scope_time": 0.0, "glint": 0.0, "breath": 1.0, "breath_state": "", "thermal": 0.0, "round_buys": [], "wet": 0.0, "nade": "", "nade_wind": 0.0, "pickup_progress": 0.0,
		"node": null,
	}
	return c

func _new_priv() -> Dictionary:
	return {"fire_cd": 0.0, "reload_timer": 0.0, "reload_dur": 0.0, "ads_held": 0.0, "contributors": {},
		"brain": null, "queue": [] as Array[MoveInput], "last_input": null, "bought": false,
		"hist": [], "avatar_shapes": PackedFloat32Array(), "avatar_tick": -1, "landed_age": 10.0,
		"sprint_out": 0.0, "fire_queued": false, "nade_fly": 0.0, "nade_type": "", "fire_was": false, "fire_block": false, "ads_block": false, "last_item": "",
		"charge": 0, # ticks the trigger of a charged weapon has been held
		"bomb_drop_cd": 0.0, "round_buys": [],
		"pickup_t": 0.0, "pickup_id": -1, "pickup_cd": 0.0,
		"switched_round": -1,
		"operators": {}, # side -> who the player is there
		"loadout_class": {}, "class_due": false, "specs": {}, # the class chosen, whether it still has to be put on, and spec_of()'s sums
		"level": 0,
		"away": {"primary": 0, "secondary": 0, "melee": 0}} # ticks until a weapon that was put away may fire

## Adds a human (host only). Takes a bot's seat when the side is full. Returns the player's entry.
func add_human(id: String, cname: String, peer: int, preferred_team: String = "", look: Dictionary = {}) -> Dictionary:
	var clean := cname.strip_edges().left(18)
	for ch in ["<", ">", "&", "\"", "'", "`", "[", "]"]:
		clean = clean.replace(ch, "")
	if clean == "":
		clean = "Operator"
	var want_team := preferred_team if preferred_team != "" else str(lobby_teams.get(id, ""))
	var team := _pick_team(want_team)
	# The seat of a bot when the side (or the free-for-all) is full
	var full: bool = (combatants.size() >= int(config["ffa_players"])) if is_ffa() else (team_ids(team).size() >= int(config["max_per_team"]))
	if full and active:
		for bid: String in (combatants.keys() if is_ffa() else team_ids(team)):
			if combatants[bid]["is_bot"]:
				remove_player(bid)
				break
	var c := _make_combatant(id, clean, team, false, peer)
	_members_rev += 1
	combatants[id] = c
	_bodies[id] = MoveBody.new()
	_priv[id] = _new_priv()
	set_look(id, look)
	if active:
		if phase == "buy":
			_prepare_for_round(c, 0 if is_ffa() else team_ids(team).size() - 1)
		elif is_ffa() and phase == "live":
			c["alive"] = false
			c["lives"] = int(config["oitc_lives"]) if mode == "oitc" else 0
			_prepare_for_round(c, 0)
		else:
			# Mid-round: watch until the next one
			c["alive"] = false
			c["respawn_timer"] = 0.0
	_roster_dirty = true
	_emit("player_joined", [id])
	_emit("announcement", ["", "%s joined" % clean, ""])
	state_changed.emit()
	return c

## The operators and finishes a player brought (GameConfig.look). They come from the player's own machine, so only what
## exists counts. Another operator is put on with the next round or life.
func set_look(id: String, look: Dictionary) -> void:
	if not combatants.has(id):
		return
	for side: String in UI.OPERATORS:
		var known: Array = UI.OPERATORS[side]
		var mapped := UIPrefs.normalize_operator(side, str(look.get(side, "")))
		_priv[id]["operators"][side] = mapped if mapped != "" else known[0]
	var asked: Variant = look.get("finishes")
	var worn := {}
	var skins := {}
	if asked is Dictionary:
		for w: String in WeaponDB.WEAPONS:
			if asked.get(w) in WeaponDB.FINISHES:
				worn[w] = asked[w]
			elif asked.get(w) is String and SkinCatalog.is_pack_skin(asked[w]):
				worn[w] = asked[w]
				skins[w] = asked[w]
	combatants[id]["finishes"] = worn
	combatants[id]["skins"] = skins
	combatants[id]["mythic"] = MythicCatalog.known(look.get("mythic"))
	_priv[id]["level"] = clampi(int(look["level"]), 0, Progression.MAX_LEVEL) if look.get("level") is int else 0
	if look.get("class") is Dictionary and not look["class"].is_empty():
		var cls := LoadoutDB.sanitize_class(look["class"], {}, false) # (what is unlocked is their own machine's to say)
		if cls != _priv[id]["loadout_class"]:
			_take_class(id, cls)
	_roster_dirty = true
	if lobby_state["status"] != "idle":
		_tell_lobby()

func remove_player(id: String) -> void:
	if not combatants.has(id):
		return
	var c: Dictionary = combatants[id]
	if c["has_bomb"] and bomb["status"] == "carried" and bomb["carrier_id"] == id:
		_drop_bomb_at(c["pos"])
	if bomb["defuser_id"] == id:
		bomb["defuser_id"] = ""
		bomb["defuse_progress"] = 0.0
	var was_bot: bool = c["is_bot"]
	_erase(id)
	_roster_dirty = true
	_emit("player_left", [id])
	if not was_bot:
		if human_count() == 0 and dedicated:
			if active:
				# Nobody left to play for: back to an empty lobby in this server's configured mode
				active = false
				_reset_to_lobby()
				if _lobby_open():
					lobby_state["mode"] = str(config["mode"])
					_tell_lobby()
			elif _lobby_open():
				lobby_state.merge({"status": "waiting", "mode": str(config["mode"]), "votes": {}, "countdown": 0.0}, true)
				_tell_lobby()
		elif is_ffa() and phase == "live":
			_sync_bots()
	_oitc_check()
	state_changed.emit()

func _erase(id: String) -> void:
	_members_rev += 1
	combatants.erase(id)
	_bodies.erase(id)
	_priv.erase(id)
	_prev_pos.erase(id)

func _sync_bots() -> void:
	if not config["fill_bots"]:
		return
	if is_ffa():
		var i := 0
		while combatants.size() < int(config["ffa_players"]):
			var c := _add_bot("ffa", i)
			_prepare_for_round(c, 0)
			i += 1
		return
	var human_side := ("defense" if _halftime_swapped else "attack") if config.get("coop", false) else ""
	var cap: int = int(config["max_per_team"])
	for team: String in ["attack", "defense"]:
		var ids := team_ids(team)
		while ids.size() > cap:
			var removed := false
			for j in range(ids.size() - 1, -1, -1):
				if combatants[ids[j]]["is_bot"]:
					remove_player(ids[j])
					ids.remove_at(j)
					removed = true
					break
			if not removed:
				break
		if team == human_side and not config.get("coop_friendly_bots", true):
			continue
		var have := team_ids(team).size()
		for i in range(have, cap):
			_add_bot(team, i)

func _add_bot(team: String, index: int) -> Dictionary:
	var id := "bot_%d" % _seq
	_seq += 1
	var used: Array[String] = []
	for c: Dictionary in combatants.values():
		used.append(c["name"])
	var bname := MatchManager.random_bot_name(used)
	var c := _make_combatant(id, bname, team, true, 0)
	if mode == "oitc":
		c["lives"] = int(config["oitc_lives"])
	if is_ffa():
		c["skin"] = "veto" if index % 2 == 0 else "radar"
	_members_rev += 1
	combatants[id] = c
	_bodies[id] = MoveBody.new()
	var pv := _new_priv()
	pv["brain"] = BotBrain.new(BOT_ROLES[index % BOT_ROLES.size()], index)
	_priv[id] = pv
	_roster_dirty = true
	return c

func are_enemies(id_a: String, id_b: String) -> bool:
	if id_a == id_b:
		return false
	if is_ffa():
		return true
	var a: Dictionary = combatants.get(id_a, {})
	var b: Dictionary = combatants.get(id_b, {})
	return a.get("team", "") != b.get("team", "")

func _reset_for_new_half(c: Dictionary) -> void:
	_priv[c["id"]]["class_due"] = true
	c["money"] = int(WeaponDB.ECONOMY["starting_money"])
	_strip(c)
	_fill_guns(c)
	c["kill_streak"] = 0
	c["streak_score"] = 0
	c["streaks"] = []
	c["ready_streak"] = ""
	c["overdrive"] = 0.0

# ---------------------------------------------------------------------------------------------
# Rounds
# ---------------------------------------------------------------------------------------------

func _start_free_for_all() -> void:
	_new_round_world()
	round_number = 1
	grenades.clear()
	last_round_winner = ""
	last_round_reason = ""
	_clear_intel()
	bomb["status"] = "none"
	bomb["carrier_id"] = ""
	var prep := float(config.get("ffa_prep_time", 0.0)) if mode == "ffa" else 0.0
	phase = "buy" if prep > 0.0 else "live"
	_live_t = 0.0
	safe_zone = {"active": false, "center": Vector3.ZERO, "radius": 0.0, "start_radius": 0.0, "final_radius": float(config["zone_final_radius"]), "closes_in": 0.0}
	phase_timer = prep if prep > 0.0 else (float(config["oitc_time"]) if mode == "oitc" else 0.0)
	# One at a time, so each spawn is picked away from those already placed
	for c: Dictionary in combatants.values():
		c["alive"] = false
	for c: Dictionary in combatants.values():
		_prepare_for_round(c, 0)
	_sync_bots()
	_emit("round_started", [1])
	_emit("phase_changed", [phase])
	if mode == "oitc":
		_emit("announcement", ["ONE IN THE CHAMBER", "One bullet. A kill gives another. %d lives" % int(config["oitc_lives"]), ""])
	elif prep > 0.0:
		_emit("announcement", ["FREE FOR ALL", "Pick your loadout — live in %ds" % roundi(prep), ""])
	else:
		_emit("announcement", ["FREE FOR ALL", "Everyone is an enemy. First to %d kills wins" % int(config["ffa_kills"]), ""])

## Free play: the map to yourself, no clock, no score, nothing ends. Money never runs out, the armory is open
## everywhere, the bomb can be planted and defused over and over, and bots are targets if you ask for any.
func _start_free_play() -> void:
	_new_round_world()
	round_number = 1
	grenades.clear()
	last_round_winner = ""
	last_round_reason = ""
	_clear_intel()
	phase = "live"
	phase_timer = 0.0
	var i := 0
	for c: Dictionary in combatants.values():
		c["team"] = "attack"
		c["alive"] = false
		_prepare_for_round(c, i)
		i += 1
	_freeplay_bomb_back()
	set_freeplay_bots(str(config["freeplay_bots"]), clampi(int(config["freeplay_bot_count"]), 0, 9))
	_emit("round_started", [1])
	_emit("phase_changed", [phase])
	_emit("announcement", ["TUTORIAL" if tutorial else "FREE PLAY", "", ""])

## Free play: what the bots do ("none", "targets", "moving", "fighting") and how many (0 to 9). Works mid-session.
func set_freeplay_bots(behaviour: String, count: int = -1) -> void:
	if mode != "freeplay" or not authority:
		return
	if behaviour in ["none", "targets", "moving", "fighting"]:
		config["freeplay_bots"] = behaviour
	if count >= 0:
		config["freeplay_bot_count"] = clampi(count, 0, 9)
	var want: int = 0 if config["freeplay_bots"] == "none" else int(config["freeplay_bot_count"])
	var bots := team_ids("defense")
	while bots.size() > want:
		remove_player(bots.pop_back())
	for n in range(bots.size(), want):
		_prepare_for_round(_add_bot("defense", n), n)
	state_changed.emit()

## Tutorial: friendly squadmates on the player's side that obey team orders without firing.
func set_tutorial_allies(count: int) -> void:
	if not tutorial or not authority:
		return
	var bots := team_ids("attack").filter(func(id: String) -> bool: return combatants[id]["is_bot"])
	while bots.size() > count:
		remove_player(bots.pop_back())
	for n in range(bots.size(), count):
		var bot_c := _add_bot("attack", n + 1)
		_prepare_for_round(bot_c, n + 1)
		if bot_c["primary_weapon"] == "":
			give_weapon(bot_c["id"], "peregrine")
	state_changed.emit()

## Free play: the bomb goes back into the player's hands, ready to plant again.
func _freeplay_bomb_back() -> void:
	phase = "live"
	phase_timer = 0.0
	for c: Dictionary in combatants.values():
		c["has_bomb"] = false
		c["planting"] = 0.0
		c["defusing"] = 0.0
	bomb = {"status": "none", "pos": Vector3.ZERO, "carrier_id": "", "site": "", "fuse": 0.0, "fuse_total": float(config["bomb_fuse"]), "defuse_progress": 0.0, "defuser_id": ""}
	for id: String in combatants.keys():
		if not combatants[id]["is_bot"]:
			combatants[id]["has_bomb"] = true
			bomb["status"] = "carried"
			bomb["carrier_id"] = id
			break
	_emit("phase_changed", [phase])
	_emit("bomb_state_changed", [bomb["status"], bomb["pos"], "", 0.0])

## Free play: come back now, where you stand ("here") or at the spawn ("spawn"). Full health, same kit.
func freeplay_reset(id: String, where: String = "") -> void:
	var c: Dictionary = combatants.get(id, {})
	if mode != "freeplay" or not authority or c.is_empty():
		return
	if where != "":
		config["freeplay_respawn"] = where
	var carried: bool = c["has_bomb"]
	c["alive"] = false
	_prepare_for_round(c, 0)
	c["has_bomb"] = carried

## What changes with every round: the wind turns, burned growth is green again, the birds are back.
func _new_round_world() -> void:
	var bearing := randf() * TAU
	scorched.clear()
	birds.clear()
	_emit("wind_changed", [Vector3(sin(bearing), 0.0, -cos(bearing)) * WIND_SPEED])

func _clear_intel() -> void:
	for side: String in intel.keys():
		intel[side]["kite"] = 0.0
		intel[side]["emp"] = 0.0

func _start_next_round() -> void:
	_new_round_world()
	bullets.clear()
	stop_playback()
	round_number += 1
	grenades.clear()
	dropped_weapons.clear()
	_round_last_kill = {}
	last_round_winner = ""
	last_round_reason = ""
	attack_target_site = "A" if randf() < 0.5 else "B"
	team_orders.clear()
	_clear_intel()

	# Half-time: after rounds_to_win - 1 rounds the sides swap and the economy starts again
	var rtw: int = config["rounds_to_win"]
	var halftime_after := maxi(1, rtw - 1)
	if not _halftime_swapped and round_number == halftime_after + 1 and rtw >= 3:
		_halftime_swapped = true
		_last_bomb_carrier = ""
		var tmp := score_attack
		score_attack = score_defense
		score_defense = tmp
		loss_streak_attack = 0
		loss_streak_defense = 0
		for c: Dictionary in combatants.values():
			if c["team"] == "attack": c["team"] = "defense"
			elif c["team"] == "defense": c["team"] = "attack"
			_reset_for_new_half(c)
		_emit("announcement", ["HALF-TIME", "Sides have swapped. Money is back to $%d" % int(WeaponDB.ECONOMY["starting_money"]), ""])

	# Ribeira changes at moments both sides can plan for: fog from half time, the tide when a side is two rounds from winning
	if _halftime_swapped and map.fog_top > 0.0:
		_set_map_change("fog", true)
	if not map.tide_zones.is_empty() and maxi(score_attack, score_defense) >= maxi(1, rtw - int(config["tide_wins_left"])):
		_set_map_change("tide", true)

	_sync_bots()
	var attackers := team_ids("attack")
	var defenders := team_ids("defense")
	for i in attackers.size():
		_prepare_for_round(combatants[attackers[i]], i)
	for i in defenders.size():
		_prepare_for_round(combatants[defenders[i]], i)
	# Bots share the round's plan: who takes which way, who holds where
	BotBrain.plan_round(self, attackers, defenders)

	# The bomb goes to a random attacker (humans and bots), avoiding the previous round's carrier when possible
	var pool: Array[String] = []
	for id: String in attackers:
		if attackers.size() <= 1 or id != _last_bomb_carrier:
			pool.append(id)
	if pool.is_empty():
		pool = attackers
	bomb = {"status": "dropped", "pos": map.attack_spawns[0] if not map.attack_spawns.is_empty() else Vector3.ZERO, "carrier_id": "", "site": "",
		"fuse": float(config["bomb_fuse"]), "fuse_total": float(config["bomb_fuse"]), "defuse_progress": 0.0, "defuser_id": ""}
	if not pool.is_empty():
		var carrier: String = pool[randi() % pool.size()]
		_last_bomb_carrier = carrier
		combatants[carrier]["has_bomb"] = true
		bomb["status"] = "carried"
		bomb["carrier_id"] = carrier
		bomb["pos"] = combatants[carrier]["pos"]

	phase = "buy"
	phase_timer = float(config["buy_time"])
	_roster_dirty = true
	_emit("round_started", [round_number])
	_emit("phase_changed", [phase])
	_emit("bomb_state_changed", [bomb["status"], bomb["pos"], "", 0.0])
	_emit("announcement", ["ROUND %d" % round_number, "Buy phase", ""])
	state_changed.emit()

func _prepare_for_round(c: Dictionary, spawn_index: int) -> void:
	var id: String = c["id"]
	var pv: Dictionary = _priv[id]
	var survived: bool = mode == "freeplay" or (c["alive"] and round_number > 1 and not (_halftime_swapped and round_number == int(config["rounds_to_win"])))
	var had_bomb: bool = mode == "freeplay" and c["has_bomb"]
	_wear_class(c)
	if not survived:
		_strip(c) # die and you rebuy everything
	var who: String = pv["operators"].get("defense" if c["team"] == "defense" else "attack", c["skin"])
	if who != c["skin"]:
		c["skin"] = who
		_roster_dirty = true
	c["spawn_shield"] = FFA_SPAWN_SHIELD_SEC if is_ffa() else 0.0
	c["alive"] = true
	c["hp"] = 100
	c["has_bomb"] = had_bomb
	if mode == "freeplay":
		c["money"] = int(WeaponDB.ECONOMY["max_money"])
	c["planting"] = 0.0
	c["defusing"] = 0.0
	c["flash_blind"] = 0.0
	_hands_off(c, pv)
	c["ads"] = false
	c["ads_progress"] = 0.0
	c["overdrive"] = 0.0
	c["respawn_timer"] = 0.0
	c["scope_time"] = 0.0
	c["glint"] = 0.0
	c["breath"] = 1.0
	c["breath_state"] = ""
	c["thermal"] = 0.0
	c["round_buys"] = []
	pv["bomb_drop_cd"] = 0.0
	pv["round_buys"] = []
	c["pickup_progress"] = 0.0
	pv["pickup_t"] = 0.0
	pv["pickup_id"] = -1
	pv["pickup_cd"] = 0.0
	pv["sprint_out"] = 0.0
	c["nade"] = ""
	c["nade_wind"] = 0.0
	pv["nade_fly"] = 0.0
	pv["fire_queued"] = false
	pv["fire_was"] = false
	pv["fire_block"] = false
	pv["fire_cd"] = 0.0
	pv["away"] = {"primary": 0, "secondary": 0, "melee": 0}
	pv["last_item"] = ""
	pv["ads_held"] = 0.0
	pv["contributors"] = {}
	pv["bought"] = false
	pv["queue"].clear()
	pv["last_input"] = null
	pv["hist"].clear()
	_fill_guns(c)
	if mode == "oitc":
		c["ammo"] = 1 # one in the chamber, nothing in the pocket
		c["reserve"] = 0
	if pv["brain"] != null:
		pv["brain"].on_spawn()
	_spawn(c, spawn_index)

func _spawn(c: Dictionary, index: int) -> void:
	var id: String = c["id"]
	var sp := Vector3.ZERO
	if is_ffa() or (mode == "freeplay" and c["is_bot"]):
		sp = _pick_ffa_spawn(id)
		c["yaw"] = atan2(sp.x, sp.z) # face the middle of the map
	elif mode == "freeplay" and config["freeplay_respawn"] == "here" and int(c["deaths"]) > 0:
		sp = _priv[id]["last_safe_pos"] if map.in_kill_zone(c["pos"]) else c["pos"]
		sp.y = maxf(map.floor_below(sp + Vector3(0, 0.3, 0)), map.bmin.y)
	else:
		var list := map.defense_spawns if c["team"] == "defense" else map.attack_spawns
		sp = list[index % list.size()] if not list.is_empty() else Vector3.ZERO
		c["yaw"] = PI if c["team"] == "defense" else 0.0
	c["pitch"] = 0.0
	var b: MoveBody = _bodies[id]
	b.reset(sp)
	_priv[id]["last_safe_pos"] = sp
	_prev_pos[id] = sp
	_sync_public(c, b)
	_emit_to(id, "spawn_facing", [c["yaw"]])
	_emit("spawned", [id])
	if id == local_id:
		if playback["active"] and playback["kind"] == "killcam":
			stop_playback()
		local_player_respawn_requested.emit()

## A waypoint no living player can see, the farthest from them all, with a few metres of luck.
func _pick_ffa_spawn(for_id: String) -> Vector3:
	if map.wp_pos.is_empty():
		return map.attack_spawns[0] if not map.attack_spawns.is_empty() else Vector3.ZERO
	var me: Dictionary = combatants.get(for_id, {})
	var died_at: Vector3 = me["pos"] + Vector3(0, 1.5, 0) if int(me.get("deaths", 0)) > 0 else Vector3.INF
	var others: Array[Vector3] = []
	for id: String in combatants.keys():
		var o: Dictionary = combatants[id]
		if o["alive"] and id != for_id:
			others.append(o["pos"] + Vector3(0, 1.5, 0))
	var scored: Array = []
	# ponytail: looks at one waypoint in three, picked at random; enough to find a quiet corner, a third of the work
	var first := randi() % 3
	for i in range(first, map.wp_pos.size(), 3):
		var w := map.wp_pos[i] + Vector3(0, 1.5, 0)
		if not in_safe_zone(w, 2.0):
			continue
		var nearest := 1000.0
		for o in others:
			nearest = minf(nearest, w.distance_to(o))
		if died_at != Vector3.INF:
			nearest = minf(nearest, w.distance_to(died_at)) # and not back where they just fell
		scored.append([nearest + randf() * 4.0, i])
	if scored.is_empty():
		return map.wp_pos[map.nearest_wp(safe_zone["center"])]
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	# The farthest one nobody sees; sight is only checked until one is found
	for k in mini(scored.size(), 24):
		var w2 := map.wp_pos[scored[k][1]] + Vector3(0, 1.5, 0)
		var seen := false
		for o in others:
			if map.clear_line(o, w2, 0.3):
				seen = true
				break
		if not seen:
			return map.wp_pos[scored[k][1]]
	return map.wp_pos[scored[0][1]]

func _sync_public(c: Dictionary, b: MoveBody) -> void:
	c["pos"] = Vector3(b.px, b.py, b.pz)
	c["vel"] = Vector3(b.vx, b.vy, b.vz)
	c["move_state"] = MoveBody.STATE_NAMES[b.state]
	c["crouching"] = b.crouching
	c["boost"] = b.boost
	c["thrusting"] = b.was_thrusting
	c["mantling"] = b.mantle_time > 0.0
	c["wall_normal"] = Vector3(b.wnx, 0.0, b.wnz)

# ---------------------------------------------------------------------------------------------
# The tick
# ---------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not auto_tick or not active:
		return
	if profile_path != "" and mode != "freeplay":
		profile["time_played_s"] += delta
	_acc = minf(_acc + delta, TICK * 5.0)
	while _acc >= TICK:
		_acc -= TICK
		if authority:
			step(TICK)
		else:
			_client_tick(TICK)
		_record()
	_phys_usec = Time.get_ticks_usec()

## How far between two ticks the picture is (0 to 1), for drawing smoothly at any frame rate.
func _age_fires(dt: float) -> void:
	for id: String in reveal_timers.keys():
		reveal_timers[id] -= dt
		if reveal_timers[id] <= 0.0:
			reveal_timers.erase(id)
	for id: int in fires.keys():
		fires[id]["remaining"] -= dt
		if fires[id]["remaining"] <= 0.0:
			fires.erase(id)

func tick_fraction() -> float:
	if auto_tick and _phys_usec > 0:
		var extra := maxf(0.0, float(Time.get_ticks_usec() - _phys_usec) * 1e-6)
		return clampf((_acc + extra) / TICK, 0.0, 1.0)
	return clampf(_acc / TICK, 0.0, 1.0)

## One step of the whole match (host and offline). Tests call it directly.
func step(dt: float) -> void:
	tick += 1
	_update_phase(dt)
	if not active:
		return
	var frozen := phase == "buy"
	var live := phase == "live" or phase == "bomb_planted"
	var still := _nobody_plays()
	for id: String in combatants.keys():
		if not combatants.has(id):
			continue
		var c: Dictionary = combatants[id]
		var pv: Dictionary = _priv[id]
		var b: MoveBody = _bodies[id]
		c["flash_blind"] = maxf(0.0, c["flash_blind"] - dt * 0.42)
		c["spawn_shield"] = maxf(0.0, c["spawn_shield"] - dt)
		if not c["alive"]:
			c["planting"] = 0.0
			c["defusing"] = 0.0
			pv["fire_cd"] = maxf(0.0, pv["fire_cd"] - dt)
			if (is_ffa() and phase == "live") or mode == "freeplay":
				c["respawn_timer"] -= dt
				if c["respawn_timer"] <= 0.0 and (mode != "oitc" or int(c["lives"]) > 0):
					_prepare_for_round(c, 0)
			continue

		var brain: BotBrain = pv["brain"]
		if brain != null and phase == "buy" and not pv["bought"] and not is_ffa():
			pv["bought"] = true
			var eco_ord: String = str(team_eco_orders.get(c["team"], {}).get("order", ""))
			for item: String in brain.choose_purchases(c, eco_ord):
				_buy(c, item)

		_prev_pos[id] = c["pos"]
		if brain != null:
			# A bot thinks thirty times a second (half of them each step) and holds its keys in between
			var inp: MoveInput
			if (still or (mode == "freeplay" and config["freeplay_bots"] == "targets")) and not (tutorial and c["team"] == "attack"):
				inp = MoveInput.new() # a target: stands where it is
				inp.yaw = c["yaw"]
				inp.pitch = c["pitch"]
			elif pv["last_input"] == null or (tick + brain.index) % 2 == 0:
				inp = brain.compute(self, c, b, dt * 2.0, frozen)
				if (mode == "freeplay" and config["freeplay_bots"] == "moving") or (tutorial and c["team"] == "attack"):
					inp.fire = false # a moving target or tutorial squadmate: obeys movement, never shoots
					inp.fire_pressed = false
					inp.ads = false
					inp.throw_grenade = ""
				pv["last_input"] = inp
			else:
				inp = pv["last_input"].held_copy()
			c["last_seq"] += 1
			inp.seq = c["last_seq"]
			_step_player(id, c, b, pv, inp, dt, frozen, live)
		elif id == local_id and not dedicated:
			var mine := _take_local_input()
			c["last_seq"] = mine.seq
			_step_player(id, c, b, pv, mine, dt, frozen, live)
		else:
			for theirs in _remote_inputs(pv, c):
				if c["alive"]:
					_step_player(id, c, b, pv, _still(theirs) if still else theirs, dt, frozen, live)
		_record_history(c, pv)

	if not frozen:
		var alive_ids: Array[String] = []
		for id: String in combatants.keys():
			if combatants[id]["alive"]:
				alive_ids.append(id)
		if alive_ids.size() > 1:
			alive_ids.sort()
			var alive_bodies: Array = []
			for id: String in alive_ids:
				alive_bodies.append(_bodies[id])
			MoveSim.separate_bodies(map, alive_bodies)
			for id: String in alive_ids:
				var c2: Dictionary = combatants[id]
				var b2: MoveBody = _bodies[id]
				c2["pos"] = Vector3(b2.px, b2.py, b2.pz)
				c2["vel"] = Vector3(b2.vx, b2.vy, b2.vz)

	_step_bullets(dt)
	_step_map(dt)
	if mode == "ffa" and phase == "live":
		_step_zone(dt)
	if not birds.is_empty():
		_step_birds(dt)
	_step_grenades(dt)
	if mode != "snd" and not dropped_weapons.is_empty():
		var keep: Array[Dictionary] = []
		for d: Dictionary in dropped_weapons:
			d["ttl"] = float(d["ttl"]) - dt
			if float(d["ttl"]) > 0.0:
				keep.append(d)
		dropped_weapons = keep
	_age_fires(dt)
	for side: String in intel.keys():
		intel[side]["kite"] = maxf(0.0, intel[side]["kite"] - dt)
		intel[side]["emp"] = maxf(0.0, intel[side]["emp"] - dt)
	if mode == "snd" and (phase == "live" or phase == "bomb_planted"):
		_check_win_conditions()

func _take_local_input() -> MoveInput:
	var inp: MoveInput = local_input_provider.call() if local_input_provider.is_valid() else MoveInput.new()
	if _nobody_plays():
		inp = _still(inp)
	_local_seq += 1
	inp.seq = _local_seq
	_last_local_input = inp
	return inp

## An input with nothing pressed: only where its player looks, and its place in the line.
static func _still(inp: MoveInput) -> MoveInput:
	var out := MoveInput.new()
	out.yaw = inp.yaw
	out.pitch = inp.pitch
	out.seq = inp.seq
	out.dt = inp.dt
	out.view_tick = inp.view_tick
	return out

## A remote player moves exactly once per input they sent, never on a guess: what the host holds for them is
## always "everything up to input N", which is what lets their own screen predict it to the millimetre.
## A late input means they stand still for that step and catch up two at a time when it arrives. Only after half
## a second of silence (a dead line) does the host let go of their keys.
func _remote_inputs(pv: Dictionary, c: Dictionary) -> Array[MoveInput]:
	var q: Array[MoveInput] = pv["queue"]
	var out: Array[MoveInput] = []
	if q.is_empty():
		pv["starved"] = int(pv.get("starved", 0)) + 1
		if int(pv["starved"]) > 30:
			var idle := MoveInput.new()
			idle.yaw = c["yaw"]
			idle.pitch = c["pitch"]
			out.append(idle)
		return out
	pv["starved"] = 0
	out.append(q.pop_front())
	if q.size() >= 2:
		out.append(q.pop_front())
	c["last_seq"] = out[out.size() - 1].seq
	return out

## Host: inputs from a client, oldest first (it sends the last few every tick in case one is lost).
func receive_inputs(id: String, packed: Array) -> void:
	if not authority or not _priv.has(id):
		return
	var pv: Dictionary = _priv[id]
	var q: Array[MoveInput] = pv["queue"]
	var newest: int = combatants[id]["last_seq"]
	if not q.is_empty():
		newest = q[q.size() - 1].seq
	for a: Variant in packed:
		if not (a is Array):
			continue
		var inp := MoveInput.from_array(a)
		if inp.seq > newest and q.size() < 30:
			q.append(inp)
			newest = inp.seq

# ---- What a player carries: a rifle in slot 1, a sidearm in slot 2, the knife in slot 3 ("" = an empty slot)
const GUN_SLOTS: Array[String] = ["primary", "secondary"]
const SLOTS: Array[String] = ["primary", "secondary", "melee"]

## The weapon out of its holster (a throwable may be in the hand instead for now).
func get_active_weapon(c: Dictionary) -> String:
	var gun: String = c.get(str(c["active_slot"]) + "_weapon", "")
	return gun if gun != "" else LoadoutDB.blade(c.get("melee", "knife"))

func _is_blade(weapon_id: String) -> bool:
	return WeaponDB.WEAPONS.get(weapon_id, {}).get("slot") == "melee"

## The best gun carried: the rifle, or the sidearm when there is none.
func best_gun(c: Dictionary) -> String:
	return c["primary_weapon"] if c["primary_weapon"] != "" else c["secondary_weapon"]

## [magazine, reserve] of the gun in "primary" or "secondary". `ammo` and `reserve` belong to the gun held last
## (`gun_slot`); the other one's are in `stowed`.
func rounds(c: Dictionary, slot: String) -> Array:
	return [c["ammo"], c["reserve"]] if c["gun_slot"] == slot else c["stowed"]

func _carries(c: Dictionary, item: String) -> bool:
	if NADE_KEYS.has(item):
		return int(c[NADE_KEYS[item]]) > 0
	return item == "melee" or (GUN_SLOTS.has(item) and c[item + "_weapon"] != "")

## Down to what everybody starts with: the free revolver (in free for all the chosen guns, by default the Kairos and the revolver), no kit, no throwables.
func _strip(c: Dictionary) -> void:
	if mode == "ffa":
		var chosen: String = str(_priv.get(c["id"], {}).get("ffa_weapon", WeaponDB.FFA_WEAPON))
		c["primary_weapon"] = chosen if WeaponDB.WEAPONS.has(chosen) else WeaponDB.FFA_WEAPON
		var chosen_sec: String = str(_priv.get(c["id"], {}).get("ffa_secondary", WeaponDB.STARTER_WEAPON))
		c["secondary_weapon"] = chosen_sec if (WeaponDB.WEAPONS.has(chosen_sec) and WeaponDB.WEAPONS[chosen_sec]["slot"] == "secondary") else WeaponDB.STARTER_WEAPON
	else:
		c["primary_weapon"] = ""
		c["secondary_weapon"] = WeaponDB.STARTER_WEAPON
	c["has_defuse_kit"] = false
	c["mollies"] = 0
	c["flashes"] = 0
	c["smokes"] = 0

func _full_rounds(c: Dictionary, weapon_id: String) -> Array:
	var spec := spec_of(c["id"], weapon_id) if weapon_id != "" else {}
	return [int(spec.get("mag_size", 0)), int(spec.get("reserve_max", 0))]

## Every gun carried full, the best one in the hand.
func _fill_guns(c: Dictionary) -> void:
	c["weapon"] = best_gun(c)
	c["active_slot"] = GUN_SLOTS[0 if c["primary_weapon"] != "" else 1]
	c["gun_slot"] = c["active_slot"]
	var full := _full_rounds(c, c["weapon"])
	c["ammo"] = full[0]
	c["reserve"] = full[1]
	c["stowed"] = _full_rounds(c, c["secondary_weapon"] if c["gun_slot"] == "primary" else "")

## A full gun into its own slot; the other slot is left alone.
func _give_gun(c: Dictionary, weapon_id: String, in_hand: bool) -> void:
	var pv: Dictionary = _priv[c["id"]]
	var slot: String = WeaponDB.WEAPONS[weapon_id]["slot"]
	c[slot + "_weapon"] = weapon_id
	c["weapon"] = best_gun(c)
	pv["away"][slot] = 0
	if in_hand and c["active_slot"] != slot:
		pv["last_item"] = c["active_slot"]
		_take_out(c, pv, slot)
	var full := _full_rounds(c, weapon_id)
	if c["gun_slot"] == slot:
		_hands_off(c, pv)
		c["ads_progress"] = 0.0
		c["ammo"] = full[0]
		c["reserve"] = full[1]
	else:
		c["stowed"] = full

## The other blade in the sheath. In a hand that has the old one out it changes at once; `in_hand` takes it out as well.
func _give_blade(c: Dictionary, weapon_id: String, in_hand: bool) -> void:
	var pv: Dictionary = _priv[c["id"]]
	c["melee"] = weapon_id
	if not pv["loadout_class"].is_empty():
		pv["loadout_class"]["melee"] = weapon_id # (the class is put on again for the second half)
	if c["active_slot"] == "melee":
		_hands_off(c, pv) # a heavy cut on its way was the other one's
	elif in_hand:
		pv["last_item"] = c["active_slot"]
		_take_out(c, pv, "melee")

## One weapon away, another out. Each keeps its own rounds and its own bolt: the sidearm does not wait for the rifle's,
## and a rifle put away after a shot is no sooner ready than one kept in the hand.
func _take_out(c: Dictionary, pv: Dictionary, slot: String) -> void:
	_hands_off(c, pv)
	pv["away"][c["active_slot"]] = ceili(float(pv["fire_cd"]) / TICK)
	pv["fire_cd"] = float(pv["away"][slot]) * TICK
	pv["away"][slot] = 0
	pv["ads_block"] = slot == "melee" or pv["nade_fly"] > 0.0 # (a right button still down from aiming is no heavy cut)
	c["active_slot"] = slot
	c["ads_progress"] = 0.0
	if slot != "melee" and c["gun_slot"] != slot:
		c["gun_slot"] = slot
		var other: Array = c["stowed"]
		c["stowed"] = [c["ammo"], c["reserve"]]
		c["ammo"] = other[0]
		c["reserve"] = other[1]

## Whatever the hands were doing with the weapon stops.
func _hands_off(c: Dictionary, pv: Dictionary) -> void:
	c["reloading"] = false
	c["reload_progress"] = 0.0
	c["reload_stage"] = ""
	pv["reload_timer"] = 0.0
	c["charge"] = 0.0
	pv["charge"] = 0

## One player, one step: weapon handling, the bomb, movement, grenades, the shot. Runs on the host for everyone
## and on a client for its own player (prediction): there it changes nothing but that player.
func _step_player(id: String, c: Dictionary, b: MoveBody, pv: Dictionary, inp: MoveInput, dt: float, frozen: bool, live: bool) -> void:
	pv["fire_cd"] = maxf(0.0, pv["fire_cd"] - dt)
	c["yaw"] = inp.yaw
	c["pitch"] = clampf(inp.pitch, -1.48, 1.48)

	for s: String in SLOTS:
		pv["away"][s] = maxi(0, int(pv["away"][s]) - 1)

	# What is in the hand: a gun, the knife or a throwable. Q ("last") takes out whatever was there before, or the
	# first of the others when that is gone (a thrown grenade, a rifle lost with a life).
	var held: String = c["nade"] if c["nade"] != "" else str(c["active_slot"])
	var want_item: String = inp.select_slot
	if want_item == "last":
		want_item = pv["last_item"]
		if want_item == held or not _carries(c, want_item):
			want_item = SLOTS.filter(func(s: String) -> bool: return s != held and _carries(c, s))[0]
	if not frozen and NADE_KEYS.has(want_item) and want_item != held and pv["nade_fly"] <= 0.0 and _carries(c, want_item):
		c["nade"] = want_item
		c["nade_wind"] = 0.0
		_hands_off(c, pv)
	elif SLOTS.has(want_item) and _carries(c, want_item):
		c["nade"] = "" # a weapon key puts the throwable away
		c["nade_wind"] = 0.0
		if want_item != c["active_slot"]:
			_take_out(c, pv, want_item)
		if want_item != held:
			# Out of the holster: it cannot fire until it is up
			pv["sprint_out"] = maxf(pv["sprint_out"], float(spec_of(id, get_active_weapon(c))["draw_block"]))
	var now_held: String = c["nade"] if c["nade"] != "" else str(c["active_slot"])
	if now_held != held:
		pv["last_item"] = held

	var wid := get_active_weapon(c)
	var spec := spec_of(id, wid)
	var is_gun: bool = spec["slot"] != "melee"
	var scoped := WeaponDB.is_scoped(wid)
	# The bolt kicks you out of the scope; keep holding and it comes back once chambered. Iron sights stay up, and so
	# does the scope of a semi-auto: no bolt to work.
	c["ads"] = inp.ads and is_gun and c["nade"] == "" and pv["nade_fly"] <= 0.0 and not pv["ads_block"] and not c["reloading"] \
		and (not scoped or pv["fire_cd"] <= 0.0 or spec.get("semi_auto", false))
	var ads_time: float = spec["ads_time"]
	c["ads_progress"] = minf(1.0, c["ads_progress"] + dt / ads_time) if c["ads"] else maxf(0.0, c["ads_progress"] - dt / (ads_time * 0.5))
	pv["ads_held"] = pv["ads_held"] + dt if c["ads"] else 0.0
	_step_scope(c, inp, scoped and c["ads_progress"] >= WeaponDB.SCOPE_IN, dt, b, wid)

	if c["reloading"] and (c["nade"] != "" or pv["nade_fly"] > 0.0):
		_hands_off(c, pv)
	if c["reloading"]:
		pv["reload_timer"] -= dt
		if pv["reload_timer"] <= 0.0:
			_reload_step_done(c, pv, spec)
		else:
			c["reload_progress"] = clampf(1.0 - pv["reload_timer"] / maxf(0.01, pv["reload_dur"]), 0.0, 1.0)
	elif is_gun and c["nade"] == "" and pv["nade_fly"] <= 0.0 and c["ammo"] < int(spec["mag_size"]) and c["reserve"] > 0 and (inp.reload or (c["ammo"] == 0 and pv["fire_cd"] <= 0.0)):
		_start_reload(c, pv, spec)

	var lock := _bomb_interact(id, c, b, inp, dt)

	if authority and inp.use_streak != "" and live:
		_use_streak(c, inp.use_streak)
	# Stoop: a full meter and more speed while it lasts; enemy EMP disables jetpack boost
	var jammed := is_emp_jammed(c)
	c["overdrive"] = maxf(0.0, c["overdrive"] - dt)
	if c["overdrive"] > 0.0 and not jammed:
		b.boost = 100.0
	var mult: float = spec["move_speed_mult"] * (WeaponDB.OVERDRIVE_SPEED_MULT if c["overdrive"] > 0.0 else 1.0)
	# Sitting in the scope costs a little more speed
	if c["scope_time"] > float(WeaponDB.SCOPE["sway_from"]):
		mult *= float(WeaponDB.SCOPE["hard_move_mult"])
	# A rifle shot roots the shooter for a moment
	if scoped and pv["fire_cd"] > float(spec["cycle_time"]) - Feel.HEAVY_SHOT_SLOW_SEC:
		mult *= Feel.HEAVY_SHOT_SLOW
	# Tide water: slower the deeper it is, and nobody slides through it
	c["wet"] = map.water_depth(c["pos"], float(map_state["tide"])) if float(map_state["tide"]) > 0.0 else 0.0
	if c["wet"] > WET_FROM_M:
		mult *= lerpf(0.85, 0.6, clampf(float(c["wet"]) / WET_KNEE_M, 0.0, 1.0))
		inp.crouch_pressed = false
	var was_down := b.on_ground()
	if b.state == MoveBody.GROUNDED and (c["ads"] or c["crouching"]):
		mult *= float(LoadoutDB.perk(c["perks"], "ads_move_mult"))
	if jammed:
		b.boost = 0.0
	var fuel := b.boost
	MoveSim.step(b, inp, map, mult, frozen or lock)
	if jammed:
		b.boost = 0.0
	elif b.boost > fuel: # (Overclock)
		b.boost = minf(100.0, b.boost + (b.boost - fuel) * (float(LoadoutDB.perk(c["perks"], "boost_regen_mult")) - 1.0))
	if authority and not map.perches.is_empty() and (c["sprinting"] or (not was_down and b.on_ground() and b.land_impact > 3.0)):
		_startle_birds(c["pos"], id)
	if not _replaying and b.chain != 0:
		chain_kept.emit(id, MoveSim.CHAIN_NAMES[b.chain], b.speed_xz())
	if not _replaying and was_down != b.on_ground():
		if was_down and b.vy > 2.0:
			player_jumped.emit(id)
		elif not was_down:
			player_landed.emit(id, b.land_impact)
	_sync_public(c, b)
	if authority and not map.kill_zones.is_empty():
		var feet := b.pos()
		if map.in_kill_zone(feet):
			_apply_damage("", id, int(c["hp"]), "fall", {}, feet, "body")
			return
		# Ground contact may be just the outside of the capsule catching a lip.
		if b.on_ground() and absf(map.floor_below(feet) - feet.y) < 0.01:
			pv["last_safe_pos"] = feet
	c["sprinting"] = inp.sprint and inp.forward > 0.1 and b.state == MoveBody.GROUNDED and not c["crouching"] and not inp.ads
	# Out of a sprint a gun has to come back to the hip before it can fire; melee strikes immediately while running
	pv["sprint_out"] = maxf(float(spec["sprint_out"]), pv["sprint_out"] - dt) if (c["sprinting"] and is_gun) else maxf(0.0, pv["sprint_out"] - dt)
	c["weapon"] = best_gun(c)
	c["ready_streak"] = c["streaks"][0] if not c["streaks"].is_empty() else ""
	var side_intel: Dictionary = intel.get(c["team"], {})
	c["active_streak"] = "stoop" if c["overdrive"] > 0.0 else ("emp" if side_intel.get("emp", 0.0) > 0.0 else ("kite" if side_intel.get("kite", 0.0) > 0.0 else ""))

	pv["bomb_drop_cd"] = maxf(0.0, float(pv.get("bomb_drop_cd", 0.0)) - dt)
	if authority:
		if mode == "snd" and phase in ["buy", "live"] and c["alive"] and inp.drop_bomb and c["has_bomb"] and bomb["status"] == "carried" and bomb["carrier_id"] == id:
			c["has_bomb"] = false
			c["planting"] = 0.0
			pv["bomb_drop_cd"] = 1.5
			var fwd := Vector3(-sin(c["yaw"]), 0.0, -cos(c["yaw"]))
			var drop_dist := 1.5
			if map != null and map.raycast(c["pos"] + Vector3(0, 0.9, 0), fwd, 1.85):
				drop_dist = maxf(0.0, map.hit_dist - 0.35)
			var drop_pos: Vector3 = c["pos"] + fwd * drop_dist
			if map != null:
				var fl := map.floor_below(drop_pos + Vector3(0, 0.9, 0))
				if fl > -999.0 and absf(fl - c["pos"].y) <= 4.0:
					drop_pos.y = fl
			_drop_bomb_at(drop_pos)
			_roster_dirty = true
		elif c["has_bomb"] and bomb["status"] == "carried" and bomb["carrier_id"] == id:
			bomb["pos"] = c["pos"] + Vector3(0, 0.8, 0)
		elif c["team"] == "attack" and bomb["status"] == "dropped" and float(pv.get("bomb_drop_cd", 0.0)) <= 0.0:
			var d: Vector3 = bomb["pos"] - c["pos"]
			if Vector2(d.x, d.z).length() < 1.35 and absf(d.y) < 1.5:
				c["has_bomb"] = true
				bomb["status"] = "carried"
				bomb["carrier_id"] = id
				_emit("bomb_state_changed", ["carried", bomb["pos"], "", 0.0])

	if not lock and float(c["planting"]) <= 0.0 and float(c["defusing"]) <= 0.0 and not frozen and live:
		_pickup_interact(id, c, pv, inp, dt)
	else:
		pv["pickup_t"] = 0.0
		pv["pickup_id"] = -1
		c["pickup_progress"] = 0.0

	_step_throw(id, c, b, pv, inp, dt, frozen or lock)

	# Rounds going in one by one stop for a shot, as soon as there is one to fire (the click that throws is not one)
	if c["reload_stage"] != "" and inp.fire_pressed and not pv["fire_block"] and c["ammo"] > 0 and pv["fire_cd"] <= WeaponDB.FIRE_GRACE_SEC and not frozen and not lock:
		_hands_off(c, pv)

	# A trigger pulled while the weapon is still coming out of the sprint fires the moment it is up. A charged weapon's
	# fires as it is let go, and by how long it was held; a reload key, a sprint or another weapon lets the charge go.
	var coils: bool = spec.has("charged")
	var held_for := int(pv["charge"])
	pv["charge"] = 0
	if spec.has("heavy") and c["nade"] == "" and pv["nade_fly"] <= 0.0 and not frozen and not lock \
			and _step_heavy(id, c, b, pv, wid, spec, inp, held_for):
		pv["fire_queued"] = false
	elif pv["fire_block"] or c["nade"] != "" or pv["nade_fly"] > 0.0:
		pv["fire_queued"] = false # a hand busy with a throwable: the click belongs to that, in a sprint too
	elif pv["sprint_out"] > 0.0:
		pv["fire_queued"] = pv["fire_queued"] or inp.fire_pressed
	elif frozen or lock or c["reloading"] or (coils and (inp.reload or _nobody_plays())):
		pv["fire_queued"] = false
	elif held_for > 0 or inp.fire_pressed or pv["fire_queued"]:
		if pv["fire_cd"] > WeaponDB.FIRE_GRACE_SEC:
			pv["fire_queued"] = coils and inp.fire # its trigger may be down before it is ready
		elif coils and inp.fire and c["ammo"] > 0:
			pv["fire_queued"] = false
			pv["charge"] = mini(held_for + 1, 63)
		else:
			pv["fire_queued"] = false
			_fire(id, c, b, pv, wid, spec, inp, held_for)
	c["charge"] = minf(1.0, float(pv["charge"]) * TICK / float(spec["charged"]["full"])) if coils else 0.0

## The knife's heavy cut, one for each press of the right button. Who it hits is decided when the blade lands; until then
## (`since`: ticks from the click) whatever takes the knife out of the hand calls it off. Neither a sprint nor the draw holds
## it back: the arm takes longer than both. True while a cut is on its way.
func _step_heavy(id: String, c: Dictionary, b: MoveBody, pv: Dictionary, wid: String, spec: Dictionary, inp: MoveInput, since: int) -> bool:
	var cut: Dictionary = spec["heavy"]
	if since >= roundi(float(cut["land"]) / TICK):
		_fire(id, c, b, pv, wid, spec.merged(cut, true), inp)
	elif since > 0:
		pv["charge"] = since + 1
	elif inp.ads and not pv["ads_block"] and pv["fire_cd"] <= WeaponDB.FIRE_GRACE_SEC:
		pv["ads_block"] = true
		pv["charge"] = 1
		pv["fire_cd"] = cut["cycle_time"]
		if authority:
			_emit("heavy_started", [id], id if c["peer"] > 1 else "")
		elif not _replaying:
			heavy_started.emit(id)
	else:
		return false
	return true

## Scope: the glint that grows, the breath that runs out, the sway of a scope held too long, and M95 .50 thermal charge.
func _step_scope(c: Dictionary, inp: MoveInput, full: bool, dt: float, b: MoveBody = null, wid: String = "") -> void:
	var sc: Dictionary = WeaponDB.SCOPE
	c["scope_time"] = float(c["scope_time"]) + dt if full else 0.0
	var state: String = c["breath_state"]
	if full and inp.sprint and state != "recovering" and c["breath"] > 0.0:
		c["breath"] = maxf(0.0, c["breath"] - dt / (float(sc["breath_sec"]) * float(LoadoutDB.perk(c["perks"], "breath_mult"))))
		state = "holding" if c["breath"] > 0.0 else "recovering"
	else:
		if state == "holding":
			state = ""
		c["breath"] = minf(1.0, c["breath"] + dt / float(sc["breath_recover_sec"]))
		if state == "recovering" and c["breath"] >= 1.0:
			state = ""
	c["breath_state"] = state
	c["glint"] = clampf((float(c["scope_time"]) - float(sc["glint_from"])) / (float(sc["glint_full"]) - float(sc["glint_from"])), 0.0, 1.0)
	var th_cfg: Dictionary = WeaponDB.THERMAL
	var has_thermal := bool(WeaponDB.WEAPONS.get(wid, {}).get("thermal_scope", false))
	var hspd := sqrt(b.vx * b.vx + b.vz * b.vz) if b != null else 0.0
	var grounded := b.on_ground() if b != null else true
	if full and has_thermal and grounded and hspd <= float(th_cfg["still_speed_max"]):
		c["thermal"] = minf(1.0, float(c.get("thermal", 0.0)) + dt / float(th_cfg["charge_sec"]))
	elif full and has_thermal:
		c["thermal"] = maxf(0.0, float(c.get("thermal", 0.0)) - dt / float(th_cfg["drain_move_sec"]))
	else:
		c["thermal"] = maxf(0.0, float(c.get("thermal", 0.0)) - dt / float(th_cfg["drain_unscope_sec"]))

## How far the reticle is off the still aim right now (yaw, pitch in radians): nothing in the first moments of a
## scope or on a held breath, a slow figure-eight in a long-held scope, a heavy one while out of breath.
static func sway_of(c: Dictionary) -> Vector2:
	var t: float = c.get("scope_time", 0.0)
	if t <= 0.0:
		return Vector2.ZERO
	var sc: Dictionary = WeaponDB.SCOPE
	var state: String = c.get("breath_state", "")
	var deg := 0.0
	if state == "recovering":
		deg = float(sc["breath_out_sway_deg"])
	elif state != "holding":
		deg = float(sc["sway_deg"]) * clampf((t - float(sc["sway_from"])) / float(sc["sway_grow_sec"]), 0.0, 1.0)
	if deg <= 0.0:
		return Vector2.ZERO
	deg *= float(LoadoutDB.perk(c.get("perks", []), "sway_mult"))
	var w := TAU * float(sc["sway_hz"]) * t
	return Vector2(sin(w), 0.5 * sin(2.0 * w)) * deg_to_rad(deg)

func scope_sway(id: String) -> Vector2:
	return MatchManager.sway_of(shown(id))

## How much of `id`'s scope glint `viewer_id` sees (0 to 1): only inside the cone of the rifle's aim, never
## through a wall or smoke.
func glint_seen(viewer_id: String, id: String) -> float:
	var c: Dictionary = shown(id)
	var v: Dictionary = shown(viewer_id)
	if c.is_empty() or v.is_empty() or float(c.get("glint", 0.0)) <= 0.0 or not c["alive"]:
		return 0.0
	var from: Vector3 = c["pos"] + Vector3(0, MoveSim.eye_for(c["crouching"], c["move_state"] == "sliding"), 0)
	var to: Vector3 = v["pos"] + Vector3(0, MoveSim.eye_for(v["crouching"], v["move_state"] == "sliding"), 0)
	var d := to - from
	var dist := d.length()
	if dist < 0.5:
		return 0.0
	if MoveSim.forward_dir(c["yaw"], c["pitch"]).angle_to(d) > deg_to_rad(float(WeaponDB.SCOPE["glint_cone_deg"])):
		return 0.0
	if map != null and (map.raycast(from, d / dist, dist - 0.3) or smoke_blocks(from, to)):
		return 0.0
	return c["glint"]

## A magazine goes in as one (`reload_stage` ""). A tube is fed round by round: "start", then a "shell" each, then "end";
## with `port_load` an empty chamber gets its first round straight away ("port", as long as a start). A shot stops it at
## any point and keeps what is in.
const RELOAD_STAGES: Array[String] = ["", "start", "port", "shell", "end"]

func _start_reload(c: Dictionary, pv: Dictionary, spec: Dictionary) -> void:
	c["reloading"] = true
	c["ads"] = false
	pv["reload_timer"] = 0.0
	var by_shell := "port" if c["ammo"] == 0 and spec.get("port_load", false) else "start"
	_reload_step(c, pv, spec, by_shell if spec.has("reload_shell") else "")

func _reload_step(c: Dictionary, pv: Dictionary, spec: Dictionary, stage: String) -> void:
	c["reload_stage"] = stage
	c["reload_progress"] = 0.0
	pv["reload_dur"] = float(spec[{"": "reload_time", "port": "reload_start"}.get(stage, "reload_" + stage)])
	pv["reload_timer"] += pv["reload_dur"] # (what the step before ran over is taken off this one)

func _reload_step_done(c: Dictionary, pv: Dictionary, spec: Dictionary) -> void:
	var stage: String = c["reload_stage"]
	var room := int(spec["mag_size"]) - int(c["ammo"])
	if stage != "start" and stage != "end":
		var take := mini(room if stage == "" else 1, int(c["reserve"]))
		c["ammo"] += take
		if mode != "ffa":
			c["reserve"] -= take
		room -= take
	if stage == "" or stage == "end":
		_hands_off(c, pv)
	else:
		_reload_step(c, pv, spec, "shell" if room > 0 and c["reserve"] > 0 else "end")

# ---------------------------------------------------------------------------------------------
# The bomb
# ---------------------------------------------------------------------------------------------

## Planting and defusing. Returns true while the player is busy with the bomb (they stand still).
func _bomb_interact(id: String, c: Dictionary, b: MoveBody, inp: MoveInput, dt: float) -> bool:
	if is_ffa():
		return false
	if mode == "freeplay" and not inp.interact:
		_priv[id]["planted_held"] = false
	if not inp.interact:
		if authority:
			c["planting"] = 0.0
			if c["defusing"] > 0.0:
				c["defusing"] = 0.0
				if bomb["defuser_id"] == id:
					bomb["defuser_id"] = ""
					bomb["defuse_progress"] = 0.0
		return false

	if phase == "live" and c["team"] == "attack" and c["has_bomb"] and b.state == MoveBody.GROUNDED:
		var site := map.site_at(c["pos"])
		if not site.is_empty():
			if authority:
				c["planting"] = minf(1.0, c["planting"] + dt / PLANT_TIME_SEC)
				if c["planting"] >= 1.0:
					_plant(id, c, site)
			return true

	# Free play: whoever planted may defuse, once they have let go of the key
	if phase == "bomb_planted" and (c["team"] == "defense" or (mode == "freeplay" and not _priv[id].get("planted_held", false))) and bomb["status"] == "planted":
		var d: Vector3 = bomb["pos"] - c["pos"]
		if Vector2(d.x, d.z).length() < 2.2 and absf(d.y) < 1.6 and (bomb["defuser_id"] == "" or bomb["defuser_id"] == id):
			if authority:
				var dur := DEFUSE_TIME_KIT if c["has_defuse_kit"] else DEFUSE_TIME_NORMAL
				bomb["defuser_id"] = id
				c["defusing"] = minf(1.0, c["defusing"] + dt / dur)
				bomb["defuse_progress"] = c["defusing"]
				if c["defusing"] >= 1.0:
					c["defusing"] = 0.0
					_give_money(c, int(WeaponDB.ECONOMY["defuse_bonus"]), "Bomb defused")
					_add_streak_score(c, int(WeaponDB.STREAK_POINTS["defuse"]))
					bomb["status"] = "defused"
					bomb["defuser_id"] = ""
					bomb["defuse_progress"] = 1.0
					_emit("bomb_state_changed", ["defused", bomb["pos"], bomb["site"], 0.0])
					_end_round("defense", "Bomb defused", int(WeaponDB.ECONOMY["win_bomb_defused"]), "defuse")
			return true

	if authority:
		c["planting"] = 0.0
		c["defusing"] = 0.0
	return false

func _drop_weapon_from(c: Dictionary, drop_pos: Vector3, slot: String = "") -> void:
	if mode == "oitc":
		return
	if slot == "":
		if c["primary_weapon"] != "":
			slot = "primary"
		elif c["secondary_weapon"] != "" and c["secondary_weapon"] != WeaponDB.STARTER_WEAPON:
			slot = "secondary"
		else:
			return
	var wid: String = str(c[slot + "_weapon"])
	if wid == "" or not WeaponDB.WEAPONS.has(wid):
		return
	var mag := rounds(c, slot)
	var pos := drop_pos
	if map != null:
		var fl := map.floor_below(pos + Vector3(0, 0.9, 0))
		if fl > -999.0 and absf(fl - pos.y) <= 4.0:
			pos.y = fl
	dropped_weapons.append({"id": _seq, "weapon_id": wid, "slot": slot, "pos": pos, "yaw": float(c.get("yaw", 0.0)),
		"ammo": int(mag[0]), "reserve": int(mag[1]), "finish": str(c.get("finishes", {}).get(wid, "carbon")),
		"owner_team": str(c.get("team", "")), "ttl": PICKUP_FFA_TTL})
	_seq += 1
	while dropped_weapons.size() > PICKUP_MAX_DROPS:
		dropped_weapons.pop_front()

func nearest_pickup(id: String) -> Dictionary:
	if mode == "oitc" or phase in ["lobby", "round_end", "match_end"] or dropped_weapons.is_empty():
		return {}
	var c: Dictionary = combatants.get(id, {})
	if c.is_empty() or not c["alive"]:
		return {}
	var pos: Vector3 = c["pos"]
	var fwd := Vector3(-sin(float(c["yaw"])), 0.0, -cos(float(c["yaw"])))
	var best: Dictionary = {}
	var best_score := INF
	for d: Dictionary in dropped_weapons:
		var dp: Vector3 = d["pos"]
		var dy := absf(dp.y - pos.y)
		var dist := Vector2(dp.x - pos.x, dp.z - pos.z).length()
		if dist > PICKUP_RANGE_M or dy >= 1.6:
			continue
		var slot: String = str(d["slot"])
		var wid: String = str(d["weapon_id"])
		if str(c[slot + "_weapon"]) == wid:
			var cur := rounds(c, slot)
			if int(cur[0]) + int(cur[1]) >= int(d["ammo"]) + int(d["reserve"]):
				continue
		var to_d := Vector3(dp.x - pos.x, 0.0, dp.z - pos.z)
		var align := fwd.dot(to_d.normalized()) if dist > 0.05 else 1.0
		var score := dist - align * 0.45
		if score < best_score:
			best_score = score
			best = d
	return best

func _pickup_interact(id: String, c: Dictionary, pv: Dictionary, inp: MoveInput, dt: float) -> void:
	pv["pickup_cd"] = maxf(0.0, float(pv.get("pickup_cd", 0.0)) - dt)
	var drop := nearest_pickup(id)
	if inp.interact and not drop.is_empty() and float(pv["pickup_cd"]) <= 0.0:
		if int(pv.get("pickup_id", -1)) != int(drop["id"]):
			pv["pickup_id"] = int(drop["id"])
			pv["pickup_t"] = 0.0
		pv["pickup_t"] = float(pv["pickup_t"]) + dt
		c["pickup_progress"] = clampf(float(pv["pickup_t"]) / PICKUP_TIME_SEC, 0.0, 1.0)
		if float(pv["pickup_t"]) >= PICKUP_TIME_SEC:
			pv["pickup_t"] = 0.0
			pv["pickup_id"] = -1
			c["pickup_progress"] = 0.0
			pv["pickup_cd"] = 0.5
			if authority:
				_complete_pickup(id, c, pv, drop)
	else:
		pv["pickup_t"] = 0.0
		pv["pickup_id"] = -1
		c["pickup_progress"] = 0.0

func _complete_pickup(id: String, c: Dictionary, pv: Dictionary, drop: Dictionary) -> void:
	var idx := dropped_weapons.find_custom(func(d: Dictionary) -> bool: return int(d["id"]) == int(drop["id"]))
	if idx < 0:
		return
	var taken: Dictionary = dropped_weapons[idx]
	dropped_weapons.remove_at(idx)
	var slot: String = str(taken["slot"])
	var wid: String = str(taken["weapon_id"])
	var old_wid: String = str(c[slot + "_weapon"])
	if old_wid != "" and (slot == "primary" or old_wid != WeaponDB.STARTER_WEAPON):
		_drop_weapon_from(c, taken["pos"], slot)
	c[slot + "_weapon"] = wid
	c["finishes"][wid] = str(taken.get("finish", "carbon"))
	if c["gun_slot"] != slot:
		c["stowed"] = [c["ammo"], c["reserve"]]
		c["gun_slot"] = slot
	c["active_slot"] = slot
	c["ammo"] = int(taken["ammo"])
	c["reserve"] = int(taken["reserve"])
	c["nade"] = ""
	c["nade_wind"] = 0.0
	_hands_off(c, pv)
	c["weapon"] = best_gun(c)
	pv["specs"].erase(wid)
	pv["sprint_out"] = maxf(float(pv["sprint_out"]), float(spec_of(id, wid)["draw_block"]))
	_roster_dirty = true
	_emit("weapon_picked_up", [id, wid])

func _plant(id: String, c: Dictionary, site: Dictionary) -> void:
	_priv[id]["planted_held"] = true
	c["has_bomb"] = false
	c["planting"] = 0.0
	_give_money(c, int(WeaponDB.ECONOMY["plant_bonus"]), "Bomb planted")
	_add_streak_score(c, int(WeaponDB.STREAK_POINTS["plant"]))
	var fuse: float = config["bomb_fuse"]
	bomb = {"status": "planted", "pos": c["pos"] + Vector3(0, 0.08, 0), "carrier_id": "", "site": site["id"],
		"fuse": fuse, "fuse_total": fuse, "defuse_progress": 0.0, "defuser_id": "", "planter_id": id}
	phase = "bomb_planted"
	phase_timer = fuse
	_emit("phase_changed", [phase])
	_emit("bomb_state_changed", ["planted", bomb["pos"], bomb["site"], fuse])
	_emit("announcement", ["BOMB PLANTED AT %s" % site["id"], "%d seconds until it goes off" % int(fuse), "#ef4444"])
	state_changed.emit()

func _drop_bomb_at(pos: Vector3) -> void:
	# Also covers a disconnect, midair death or deliberate toss over the chasm.
	if map != null and not map.kill_zones.is_empty():
		var ground := map.floor_below(pos + Vector3.UP * 0.05)
		if not is_finite(ground) or map.in_kill_zone(Vector3(pos.x, ground, pos.z)) or map.in_kill_zone(pos):
			pos = _priv[bomb["carrier_id"]]["last_safe_pos"]
		else:
			pos.y = ground
	bomb["status"] = "dropped"
	bomb["carrier_id"] = ""
	bomb["pos"] = pos + Vector3(0, 0.15, 0)
	_emit("bomb_state_changed", ["dropped", bomb["pos"], "", 0.0])

func _detonate_bomb() -> void:
	bomb["status"] = "exploded"
	_emit("explosion", ["bomb", bomb["pos"], 18.0])
	_emit("bomb_state_changed", ["exploded", bomb["pos"], bomb["site"], 0.0])
	for id: String in combatants.keys():
		var c: Dictionary = combatants[id]
		if not c["alive"]:
			continue
		var dist: float = c["pos"].distance_to(bomb["pos"])
		if dist < 17.0:
			_apply_damage("", id, roundi(180.0 * (1.0 - dist / 18.0)), "bomb", {}, bomb["pos"], "body")
	_end_round("attack", "Bomb detonated", int(WeaponDB.ECONOMY["win_bomb_exploded"]), "explosion")

func _update_phase(dt: float) -> void:
	if phase == "lobby" or not active:
		return
	phase_timer = maxf(0.0, phase_timer - dt)
	if mode == "oitc" and phase == "live":
		if phase_timer <= 0.0:
			_oitc_finish("Most kills")
		return
	if (is_ffa() or mode == "freeplay") and phase == "live":
		return # no clock: free for all ends on the kill target, free play never
	if phase == "buy":
		if phase_timer <= 0.0:
			phase = "live"
			team_eco_orders.clear()
			if mode == "ffa":
				phase_timer = 0.0
				_live_t = 0.0
				_emit("phase_changed", [phase])
				_emit("announcement", ["FREE FOR ALL", "Weapons hot. First to %d kills wins" % int(config["ffa_kills"]), ""])
			else:
				phase_timer = float(config["round_time"])
				_emit("phase_changed", [phase])
				_emit("announcement", ["GO", "Strikers: plant the bomb at A or B. Sentinels: hold both sites", ""])
			state_changed.emit()
	elif phase == "live":
		if phase_timer <= 0.0:
			_end_round("defense", "Time ran out", int(WeaponDB.ECONOMY["win_time_expired"]), "time")
	elif phase == "bomb_planted":
		bomb["fuse"] = maxf(0.0, bomb["fuse"] - dt)
		phase_timer = bomb["fuse"]
		if bomb["fuse"] <= 0.0:
			_detonate_bomb()
	elif phase == "round_end":
		_step_outro()
		if phase_timer <= 0.0:
			var info: Dictionary = outro["info"]
			if info.get("match_over", false):
				_finish_match(info["winner"] if mode == "snd" else info["winner_name"])
			else:
				_start_next_round()
	elif phase == "match_end":
		# A server, or a host with guests, plays again by itself; alone, the end screen stays (it has PLAY AGAIN)
		if phase_timer <= 0.0 and human_count() > (0 if dedicated else 1):
			_reset_to_lobby()

func _check_win_conditions() -> void:
	var alive := get_alive_counts()
	if alive["defense"] == 0:
		_end_round("attack", "Sentinels eliminated", int(WeaponDB.ECONOMY["win_elimination"]))
	elif alive["attack"] == 0 and phase != "bomb_planted":
		_end_round("defense", "Strikers eliminated", int(WeaponDB.ECONOMY["win_elimination"]))

## `why` is the id the interface reads: "elimination", "defuse", "explosion" or "time".
func _end_round(winner: String, reason: String, win_reward: int, why: String = "elimination") -> void:
	if phase == "round_end" or phase == "match_end":
		return
	if mode == "freeplay":
		_freeplay_bomb_back() # nothing ends here: the bomb is yours again
		return
	var clutch: String = _medal["clutch"].get(winner, "")
	if combatants.has(clutch):
		_emit("medal_earned", ["clutch", clutch])
	# Losses in a row climb the loss bonus ladder; a win resets it
	if winner == "attack":
		score_attack += 1
		loss_streak_attack = 0
		loss_streak_defense += 1
	else:
		score_defense += 1
		loss_streak_defense = 0
		loss_streak_attack += 1
	for c: Dictionary in combatants.values():
		if c["team"] == winner:
			_give_money(c, win_reward, "Round won")
			continue
		# Attackers still alive when the clock runs out get nothing: no free saves
		if why == "time" and c["alive"]:
			continue
		var streak := loss_streak_attack if c["team"] == "attack" else loss_streak_defense
		_give_money(c, WeaponDB.get_loss_bonus(streak), ("Round lost, %d in a row" % streak) if streak > 1 else "Round lost")
		if c["team"] == "attack" and bomb["site"] != "":
			_give_money(c, int(WeaponDB.ECONOMY["plant_team_bonus"]), "Bomb was planted")
	_begin_outro(winner, "Strikers" if winner == "attack" else "Sentinels", why, reason, maxi(score_attack, score_defense) >= int(config["rounds_to_win"]), clutch)

# --- How a round or a match goes out ---------------------------------------------------------------------------------

## What the outro and a killcam say about their kill: the same keys as in `kill_logged`.
const KILL_KEYS: Array[String] = ["killer_id", "killer", "killer_team", "victim_id", "victim", "weapon_id", "distance", "medals", "tags", "tick"]

## Host: the play is over. Finds the kill that did it and sets the clock for all the steps; `_update_phase` walks through them.
func _begin_outro(winner: String, winner_name: String, why: String, reason: String, match_over: bool, clutch: String = "") -> void:
	last_round_winner = winner
	last_round_reason = reason
	var info := {"winner": winner, "winner_name": winner_name, "reason": why, "score_attack": score_attack, "score_defense": score_defense,
		"match_over": match_over, "killer_id": ""}
	# Two can fall in the same tick: the one that counts is the last to be hit on the side that lost
	for e: Dictionary in kill_feed:
		if why in ["elimination", "kills"] and tick - int(e["tick"]) <= 1 and e["killer_id"] != "" and (is_ffa() or e["victim_team"] != winner):
			for k in KILL_KEYS:
				info[k] = e[k]
			if clutch == e["killer_id"]:
				info["medals"] = e["medals"] + ["clutch"]
			break
	if info["killer_id"] == "" and why == "defuse" and not _round_last_kill.is_empty():
		if float(tick - int(_round_last_kill["tick"])) * TICK <= REC_SEC - 6.5:
			for k in KILL_KEYS:
				info[k] = _round_last_kill[k]
			if clutch == info["killer_id"]:
				info["medals"] = _round_last_kill["medals"] + ["clutch"]
	info["replay"] = info["killer_id"] != "" and bool(config.get("replay", true))
	phase = "round_end"
	phase_timer = 0.0
	for step in _outro_steps(info):
		phase_timer += OUTRO_SEC[step]
	outro["info"] = info
	_roster_dirty = true
	_emit("phase_changed", [phase])
	_step_outro()
	state_changed.emit()

func _outro_steps(info: Dictionary) -> Array[String]:
	var steps: Array[String] = ["fade", "result", "board"]
	if info["reason"] == "explosion": steps.push_front("blast")
	if info["replay"]: steps.insert(steps.size() - 1, "replay")
	return steps

## Which step the clock is in. `phase_timer` is the time left of all of them, so a client needs nothing but the snapshot's
## clock and what ended it (in the roster), and somebody who joins in the middle lands in the right place.
func _step_outro() -> void:
	var step := ""
	if phase == "round_end" and not outro["info"].is_empty():
		var steps := _outro_steps(outro["info"])
		var gone := -phase_timer
		while gone < 0.0 and not steps.is_empty():
			step = steps.pop_back()
			gone += OUTRO_SEC[step]
		outro["t"] = maxf(0.0, gone)
		if step == "": # not a moment left
			step = "board"
			outro["t"] = OUTRO_SEC["board"]
	else:
		outro["t"] = 0.0
	if step == outro["step"]:
		return
	outro["step"] = step
	outro["seconds"] = OUTRO_SEC.get(step, 0.0)
	if step != "blast" and step != "fade":
		stop_playback() # your own killcam ends when the grey is full, the final one with its step
	if step == "result" and authority:
		_settle()
	elif step == "replay":
		_play_kill("final", outro["info"])
	outro_step.emit(step, outro["seconds"], outro["info"])

func _end_outro() -> void:
	outro["info"] = {}
	_step_outro()

## From the full grey on nobody plays: whatever is held down, everyone stands and only looks.
func _nobody_plays() -> bool:
	return outro["step"] in ["result", "replay", "board"]

## Host, as the grey is full: what is still in the air comes to nothing, so no flash goes off over the final killcam.
func _settle() -> void:
	bullets.clear()
	grenades.assign(grenades.filter(func(g: Dictionary) -> bool: return g["active"]))
	for id: String in combatants:
		combatants[id]["flash_blind"] = 0.0
		_priv[id]["nade_fly"] = 0.0

# --- A map that changes (idea 5): river fog on the lower streets, the tide on the quay ------------------------

const TIDE_RISE_SEC := 20.0
const WET_FROM_M := 0.05     # deeper than this and the water is felt
const WET_KNEE_M := 0.45

func _set_map_change(what: String, on: bool) -> void:
	if (_fog_on if what == "fog" else _tide_on) == on:
		return
	_emit("map_changed", [what, on])
	if on:
		_map_lines.append("FOG ON THE QUAY" if what == "fog" else "TIDE IN")
		_map_line_t = maxf(_map_line_t, MAP_LINE_WAIT_SEC)
	_roster_dirty = true

const MAP_LINE_WAIT_SEC := 3.0 # after the round banner, so the line is read
var _map_lines: Array[String] = []
var _map_line_t := 0.0

## Both creep in by the clock, the same on every machine.
func _step_map(dt: float) -> void:
	if authority and not _map_lines.is_empty() and phase != "round_end":
		_map_line_t -= dt
		if _map_line_t <= 0.0:
			_emit("announcement", [_map_lines.pop_front(), "", ""])
			_map_line_t = MAP_LINE_WAIT_SEC
	map_state["fog"] = move_toward(float(map_state["fog"]), 1.0 if _fog_on else 0.0, dt / maxf(0.01, float(config["fog_roll_sec"])))
	map_state["tide"] = move_toward(float(map_state["tide"]), 1.0 if _tide_on else 0.0, dt / TIDE_RISE_SEC)

## How far a pair of eyes at `eye` sees through the river fog, in metres (1000 = no limit).
func sight_at(eye: Vector3) -> float:
	var fog: float = map_state["fog"]
	if fog <= 0.01 or map.fog_top <= 0.0 or eye.y >= map.fog_top:
		return 1000.0
	return float(config["fog_sight_m"]) / fog

## Lost in the fog: both pairs of eyes down in it and too far apart. From above it, you look out over it.
func fog_hides(eye_a: Vector3, eye_b: Vector3) -> bool:
	return eye_a.distance_to(eye_b) > maxf(sight_at(eye_a), sight_at(eye_b))

# --- The safe area of a long free for all ---------------------------------------------------------------------

## Inside the safe area (always, while there is none). `margin` metres in from the edge.
func in_safe_zone(p: Vector3, margin: float = 0.0) -> bool:
	if not safe_zone["active"]:
		return true
	var c: Vector3 = safe_zone["center"]
	return Vector2(p.x - c.x, p.z - c.z).length() <= float(safe_zone["radius"]) - margin

## The edge moves by the clock alone, so a client that knows when it started draws the same circle as the host.
func _shrink_zone(dt: float) -> void:
	if not safe_zone["active"]:
		return
	safe_zone["closes_in"] = maxf(0.0, float(safe_zone["closes_in"]) - dt)
	safe_zone["radius"] = lerpf(float(safe_zone["final_radius"]), float(safe_zone["start_radius"]),
		float(safe_zone["closes_in"]) / maxf(0.01, float(config["zone_close_sec"])))

func _step_zone(dt: float) -> void:
	_live_t += dt
	if map.fog_top > 0.0 and _live_t >= float(config["fog_after_sec"]):
		_set_map_change("fog", true)
	if not safe_zone["active"]:
		if _live_t < float(config["zone_after_sec"]):
			return
		# A random place among the most central third of the map, and a circle that starts around all of it
		var pts: Array = Array(map.wp_pos)
		var mid := Vector3.ZERO
		for w: Vector3 in pts:
			mid += w / float(pts.size())
		pts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(mid) < b.distance_squared_to(mid))
		var centre: Vector3 = pts[randi() % maxi(1, pts.size() / 3)] if not pts.is_empty() else Vector3.ZERO
		var far := float(safe_zone["final_radius"])
		for w: Vector3 in pts:
			far = maxf(far, Vector2(w.x - centre.x, w.z - centre.z).length() + 5.0)
		safe_zone = {"active": true, "center": centre, "radius": far, "start_radius": far,
			"final_radius": float(config["zone_final_radius"]), "closes_in": float(config["zone_close_sec"])}
		_roster_dirty = true
		_emit("announcement", ["THE ASH CLOSES IN", "", ""])
	_shrink_zone(dt)
	for id: String in combatants.keys():
		var c: Dictionary = combatants[id]
		var pv: Dictionary = _priv[id]
		if not c["alive"] or in_safe_zone(c["pos"]):
			pv["zone_t"] = 0.0
			continue
		pv["zone_t"] = float(pv.get("zone_t", 0.0)) + dt
		if pv["zone_t"] >= 0.5:
			pv["zone_t"] = 0.0
			_apply_damage("", id, roundi(float(config["zone_dps"]) * 0.5), "zone", {}, c["pos"], "body")

## One in the chamber ends with one player left, or on the clock: then most kills wins (score settles a tie).
func _oitc_check() -> void:
	if mode != "oitc" or phase != "live":
		return
	var left := 0
	for c: Dictionary in combatants.values():
		if int(c["lives"]) > 0:
			left += 1
	if left <= 1 and combatants.size() > 1:
		_oitc_finish("Last one alive")

func _oitc_finish(reason: String) -> void:
	var best: Dictionary = {}
	for c: Dictionary in combatants.values():
		if reason == "Last one alive" and int(c["lives"]) <= 0:
			continue
		if best.is_empty() or int(c["kills"]) > int(best["kills"]) or (int(c["kills"]) == int(best["kills"]) and int(c["score"]) > int(best["score"])):
			best = c
	_begin_outro(best.get("id", ""), best.get("name", ""), "elimination" if reason == "Last one alive" else "time", reason, true)

func _finish_match(winner_label: String) -> void:
	phase = "match_end"
	phase_timer = MATCH_END_SEC
	match_winner = winner_label
	_roster_dirty = true
	_emit("phase_changed", [phase])
	_emit("match_ended", [winner_label, get_ranked_scoreboard()])
	state_changed.emit()

# ---------------------------------------------------------------------------------------------
# Buying, money, streaks
# ---------------------------------------------------------------------------------------------

## Buys for a player. On a client it asks the host; the answer arrives as `buy_result`.
func try_buy(id: String, item_id: String) -> Dictionary:
	if not authority:
		NetManager.send_buy(item_id)
		return {"ok": true, "msg": "", "pending": true}
	var c: Dictionary = combatants.get(id, {})
	if c.is_empty():
		return {"ok": false, "msg": "Unavailable"}
	var res := _buy(c, item_id)
	_emit_to(id, "buy_result", [res["ok"], item_id, res["msg"]])
	if res["ok"]:
		_roster_dirty = true
		state_changed.emit()
	return res

## Free play: everything is free, anywhere, any time; buying again refills. Streaks are on the list too.
func _buy_free(c: Dictionary, item: String) -> Dictionary:
	if not c["alive"]:
		return {"ok": false, "msg": "Dead players cannot buy"}
	if item == "defuse_kit":
		c["has_defuse_kit"] = true
	elif item == "molly" or item == "flash" or item == "smoke":
		c[{"molly": "mollies", "flash": "flashes", "smoke": "smokes"}[item]] = int(WeaponDB.GRENADE_CAPS[item])
	elif item == "full_util":
		c["has_defuse_kit"] = true
		for g: String in ["molly", "flash", "smoke"]:
			c[NADE_KEYS[g]] = int(WeaponDB.GRENADE_CAPS[g])
		return {"ok": true, "msg": "Utility filled"}
	elif item.begins_with("streak_") and not WeaponDB.get_streak(item.trim_prefix("streak_")).is_empty():
		if not c["streaks"].has(item.trim_prefix("streak_")):
			c["streaks"].append(item.trim_prefix("streak_"))
	elif WeaponDB.WEAPONS.has(item):
		give_weapon(c["id"], item)
	else:
		return {"ok": false, "msg": "Cannot buy that"}
	return {"ok": true, "msg": "Taken"}

## Free for All: pick or change either gun during prep countdown or any time during live play (alive or dead).
func _buy_ffa(c: Dictionary, item: String) -> Dictionary:
	if not (phase in ["buy", "live"]):
		return {"ok": false, "msg": "Unavailable"}
	var spec: Dictionary = WeaponDB.WEAPONS.get(item, {})
	var slot: String = str(spec.get("slot", ""))
	if not GUN_SLOTS.has(slot):
		return {"ok": false, "msg": "Cannot buy that"}
	_priv[c["id"]]["ffa_weapon" if slot == "primary" else "ffa_secondary"] = item
	if c["alive"]:
		_give_gun(c, item, true)
	else:
		c[slot + "_weapon"] = item
		c["weapon"] = best_gun(c)
	return {"ok": true, "msg": "Equipped " + str(spec["name"])}

func try_sell(id: String, item_id: String) -> Dictionary:
	return try_buy(id, "sell:" + item_id)

static func can_sell(c: Dictionary, item_id: String) -> bool:
	return item_id in (c.get("round_buys", []) as Array)

func _sync_round_buys(c: Dictionary) -> void:
	var out: Array = []
	for e: Dictionary in _priv[c["id"]]["round_buys"]:
		out.append(str(e["item"]))
	c["round_buys"] = out

func _record_buy(c: Dictionary, item: String, cost: int, prev: String = "") -> void:
	_priv[c["id"]]["round_buys"].append({"item": item, "cost": cost, "prev": prev})
	_sync_round_buys(c)

func _reapply_bot_buys(team: String, eco_order: String) -> void:
	for id: String in combatants.keys():
		var bot_c: Dictionary = combatants[id]
		var pv: Dictionary = _priv[id]
		if not bot_c["alive"] or bot_c["team"] != team or pv["brain"] == null:
			continue
		var buys: Array = pv["round_buys"]
		while not buys.is_empty():
			var last: Dictionary = buys[buys.size() - 1]
			var r := _sell(bot_c, str(last["item"]))
			if not r["ok"]:
				buys.pop_back()
				_sync_round_buys(bot_c)
		pv["bought"] = true
		for item: String in (pv["brain"] as BotBrain).choose_purchases(bot_c, eco_order):
			_buy(bot_c, item)
	_roster_dirty = true

func _sell(c: Dictionary, item: String) -> Dictionary:
	if mode != "snd":
		return {"ok": false, "msg": "Nothing to sell here"}
	if phase != "buy":
		return {"ok": false, "msg": "Buy phase is over"}
	if not c["alive"]:
		return {"ok": false, "msg": "Dead players cannot sell"}
	var pv: Dictionary = _priv[c["id"]]
	var buys: Array = pv["round_buys"]
	var found := -1
	for i in range(buys.size() - 1, -1, -1):
		if str(buys[i]["item"]) == item:
			found = i
			break
	if found < 0:
		return {"ok": false, "msg": "Cannot sell item from earlier round"}
	var entry: Dictionary = buys[found]
	if item == "defuse_kit":
		if not c["has_defuse_kit"]:
			return {"ok": false, "msg": "Not owned"}
		c["has_defuse_kit"] = false
	elif item == "molly" or item == "flash" or item == "smoke":
		var key: String = NADE_KEYS[item]
		if int(c[key]) <= 0:
			return {"ok": false, "msg": "Not owned"}
		c[key] = int(c[key]) - 1
		if c["nade"] == item and int(c[key]) <= 0:
			c["nade"] = ""
	else:
		var spec: Dictionary = WeaponDB.WEAPONS.get(item, {})
		var slot: String = str(spec.get("slot", ""))
		if not GUN_SLOTS.has(slot) or c[slot + "_weapon"] != item:
			return {"ok": false, "msg": "Not owned"}
		var prev: String = str(entry.get("prev", ""))
		if slot == "primary":
			if WeaponDB.WEAPONS.has(prev):
				_give_gun(c, prev, c["active_slot"] == "primary")
			else:
				c["primary_weapon"] = ""
				if c["active_slot"] == "primary" or c["gun_slot"] == "primary":
					_hands_off(c, pv)
					c["active_slot"] = "secondary"
					c["gun_slot"] = "secondary"
					var sec_full := _full_rounds(c, c["secondary_weapon"])
					c["ammo"] = sec_full[0]
					c["reserve"] = sec_full[1]
					c["stowed"] = [0, 0]
		else:
			var restore_id: String = prev if WeaponDB.WEAPONS.has(prev) else WeaponDB.STARTER_WEAPON
			_give_gun(c, restore_id, c["active_slot"] == "secondary")
		c["weapon"] = best_gun(c)
	buys.remove_at(found)
	_sync_round_buys(c)
	var paid: int = int(entry["cost"])
	c["money"] = mini(int(WeaponDB.ECONOMY["max_money"]), int(c["money"]) + paid)
	_roster_dirty = true
	if not c["is_bot"]:
		_emit_to(c["id"], "money_changed", [c["id"], paid, "Sold"])
	return {"ok": true, "msg": "Sold (+$%d)" % paid}

static func full_util_plan(c: Dictionary) -> Array[String]:
	var plan: Array[String] = []
	if c.is_empty():
		return plan
	if str(c.get("team", "")) == "defense" and not bool(c.get("has_defuse_kit", false)):
		plan.append("defuse_kit")
	var have := {}
	for g: String in ["smoke", "flash", "molly"]:
		have[g] = int(c.get(NADE_KEYS[g], 0))
	for pass_i in 2:
		for g: String in ["smoke", "flash", "molly"]:
			var cap := int(WeaponDB.GRENADE_CAPS[g])
			if have[g] < (1 if pass_i == 0 else cap) and have[g] < cap:
				plan.append(g)
				have[g] += 1
	return plan

static func full_util_cost(c: Dictionary) -> int:
	var eco: Dictionary = WeaponDB.ECONOMY
	var total := 0
	for item: String in full_util_plan(c):
		total += int(eco["defuse_kit_cost"] if item == "defuse_kit" else eco[item + "_cost"])
	return total

func _buy(c: Dictionary, item: String) -> Dictionary:
	if item.begins_with("sell:"):
		return _sell(c, item.trim_prefix("sell:"))
	if mode == "freeplay":
		return _buy_free(c, item)
	if mode == "ffa":
		return _buy_ffa(c, item)
	if is_ffa():
		return {"ok": false, "msg": "Nothing to buy here"}
	if phase != "buy":
		return {"ok": false, "msg": "Buy phase is over"}
	if not c["alive"]:
		return {"ok": false, "msg": "Dead players cannot buy"}
	if item == "full_util":
		var plan := full_util_plan(c)
		if plan.is_empty():
			return {"ok": false, "msg": "Utility already full"}
		var bought := 0
		for sub: String in plan:
			if _buy(c, sub)["ok"]:
				bought += 1
		if bought == 0:
			return {"ok": false, "msg": "Not enough money"}
		return {"ok": true, "msg": "Bought full utility"}
	var eco: Dictionary = WeaponDB.ECONOMY
	if item == "defuse_kit":
		if c["team"] != "defense":
			return {"ok": false, "msg": "Sentinels only"}
		if c["has_defuse_kit"]:
			return {"ok": false, "msg": "Already owned"}
		if c["money"] < int(eco["defuse_kit_cost"]):
			return {"ok": false, "msg": "Need $%d more" % (int(eco["defuse_kit_cost"]) - int(c["money"]))}
		var kit_cost := int(eco["defuse_kit_cost"])
		c["money"] -= kit_cost
		c["has_defuse_kit"] = true
		_record_buy(c, item, kit_cost)
		return {"ok": true, "msg": "Bought a defuse kit"}
	if item == "molly" or item == "flash" or item == "smoke":
		var key: String = {"molly": "mollies", "flash": "flashes", "smoke": "smokes"}[item]
		var cost := int(eco[item + "_cost"])
		if c[key] >= int(WeaponDB.GRENADE_CAPS[item]):
			return {"ok": false, "msg": "Cannot carry more"}
		if c["money"] < cost:
			return {"ok": false, "msg": "Need $%d more" % (cost - int(c["money"]))}
		c["money"] -= cost
		c[key] += 1
		_record_buy(c, item, cost)
		return {"ok": true, "msg": "Bought"}
	var spec: Dictionary = WeaponDB.WEAPONS.get(item, {})
	if _is_blade(item): # costs nothing, but has to be earned (what a guest has earned only their own machine knows)
		if c["melee"] == item:
			return {"ok": false, "msg": "Already owned"}
		if c["id"] == local_id and not dedicated and not Progression.is_weapon_unlocked(profile, item):
			return {"ok": false, "msg": "Locked"}
		_give_blade(c, item, false)
		return {"ok": true, "msg": "Equipped " + str(spec["name"])}
	var slot: String = spec.get("slot", "")
	if not GUN_SLOTS.has(slot):
		return {"ok": false, "msg": "Cannot buy that"}
	if c[slot + "_weapon"] == item:
		return {"ok": false, "msg": "Already owned"}
	if c["money"] < int(spec["cost"]):
		return {"ok": false, "msg": "Need $%d more" % (int(spec["cost"]) - int(c["money"]))}
	var prev_gun: String = str(c[slot + "_weapon"])
	var gun_cost := int(spec["cost"])
	c["money"] -= gun_cost
	# A rifle comes into the hand. A sidearm only where there is no rifle, or where the old one was out.
	_give_gun(c, item, slot == "primary" or c["primary_weapon"] == "" or c["active_slot"] == slot)
	_record_buy(c, item, gun_cost, prev_gun)
	return {"ok": true, "msg": "Bought " + str(spec["name"])}

func _give_money(c: Dictionary, amount: int, reason: String) -> void:
	if is_ffa() or mode == "freeplay":
		return
	var before: int = c["money"]
	c["money"] = mini(int(WeaponDB.ECONOMY["max_money"]), before + amount)
	if c["money"] > before:
		_roster_dirty = true
		if not c["is_bot"]:
			_emit_to(c["id"], "money_changed", [c["id"], int(c["money"]) - before, reason])

## Crossing a streak's score earns it (one of each held at a time). Past the top one the count starts again.
func _add_streak_score(c: Dictionary, points: int) -> void:
	if is_ffa():
		return # Kite and Eyrie are shared with a team: free for all has none
	var before: int = c["streak_score"]
	c["streak_score"] = before + points
	for s: Dictionary in WeaponDB.STREAKS:
		if before < int(s["score"]) and c["streak_score"] >= int(s["score"]) and not c["streaks"].has(s["id"]):
			c["streaks"].append(s["id"])
	if c["streak_score"] >= int(WeaponDB.STREAKS[WeaponDB.STREAKS.size() - 1]["score"]):
		c["streak_score"] = 0
	_roster_dirty = true

func _use_streak(c: Dictionary, sid: String) -> void:
	var idx: int = c["streaks"].find(sid)
	if idx < 0:
		return
	c["streaks"].remove_at(idx)
	var dur: float = WeaponDB.get_streak(sid).get("duration", 6.0)
	if sid == "stoop":
		c["overdrive"] = dur
	else:
		intel[c["team"]][sid] = dur
		if sid == "emp":
			_emit("announcement", ["EMP DEPLOYED", "Enemy exo jetpacks disabled for %ds" % int(dur), ""])
	_roster_dirty = true
	_emit("streak_used", [c["id"], sid])

## The first streak the local player holds, to put in their next input ("" when none).
func activate_streak(id: String) -> String:
	var c: Dictionary = combatants.get(id, {})
	if c.is_empty() or c["streaks"].is_empty() or not c["alive"]:
		return ""
	return c["streaks"][0]

## Free for all: a dead human asks to come back now (their killcam ended or was skipped).
func request_respawn(id: String) -> void:
	if not authority:
		NetManager.send_respawn()
		return
	var c: Dictionary = combatants.get(id, {})
	if not c.is_empty() and not c["alive"] and (is_ffa() or mode == "freeplay"):
		c["respawn_timer"] = 0.0

func skip_local_killcam() -> void:
	if playback["active"] and playback["kind"] == "killcam":
		stop_playback()
	killcam_cancelled.emit()
	if is_ffa() or mode == "freeplay":
		request_respawn(local_id)

# ---------------------------------------------------------------------------------------------
# Shooting
# ---------------------------------------------------------------------------------------------

func _can_damage(shooter_id: String, target: Dictionary) -> bool:
	return target["alive"] and target["spawn_shield"] <= 0.0 and not (is_ffa() and phase != "live") and phase != "round_end" and phase != "match_end" \
		and target["id"] != shooter_id and (config["friendly_fire"] or are_enemies(shooter_id, target["id"]))

func _record_history(c: Dictionary, pv: Dictionary) -> void:
	var hist: Array = pv["hist"]
	var shapes := PackedFloat32Array()
	if pv["avatar_tick"] >= tick - 2:
		shapes = pv["avatar_shapes"]
	hist.append([tick, c["pos"], c["yaw"], c["crouching"], c["move_state"] == "sliding", shapes])
	if hist.size() > HISTORY:
		hist.pop_front()

## A character's own hit shapes for this tick (host only), from HitShapes.from_areas(). Without them the built-in
## figure is used. The controller that owns the character calls this once a tick.
func set_hit_shapes(id: String, shapes: PackedFloat32Array) -> void:
	if _priv.has(id):
		_priv[id]["avatar_shapes"] = shapes
		_priv[id]["avatar_tick"] = tick

## Where a player's hit shapes were at a host tick (fractional), no more than half a second back.
func shapes_at(id: String, at_tick: float) -> PackedFloat32Array:
	var c: Dictionary = combatants[id]
	var hist: Array = _priv[id]["hist"]
	if hist.is_empty() or at_tick < 0.0 or at_tick >= float(tick):
		if not hist.is_empty() and not hist[hist.size() - 1][5].is_empty():
			return hist[hist.size() - 1][5]
		return HitShapes.figure(c["pos"], c["yaw"], c["crouching"], c["move_state"] == "sliding")
	var want := maxf(at_tick, float(tick - MAX_REWIND_TICKS))
	var lo: Array = hist[0]
	var hi: Array = hist[hist.size() - 1]
	for i in range(hist.size() - 1, -1, -1):
		if float(hist[i][0]) <= want:
			lo = hist[i]
			hi = hist[mini(i + 1, hist.size() - 1)]
			break
	var span := float(hi[0] - lo[0])
	var f := clampf((want - float(lo[0])) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var pos: Vector3 = lo[1].lerp(hi[1], f)
	if not lo[5].is_empty():
		return HitShapes.shifted(lo[5], pos - lo[1])
	return HitShapes.figure(pos, lerp_angle(lo[2], hi[2], f), lo[3], lo[4])

## Which way a player was facing at a host tick (see shapes_at).
func _yaw_at(id: String, at_tick: float) -> float:
	var hist: Array = _priv[id]["hist"]
	for i in range(hist.size() - 1, -1, -1):
		if at_tick >= 0.0 and float(hist[i][0]) <= maxf(at_tick, float(tick - MAX_REWIND_TICKS)):
			return hist[i][2]
	return combatants[id]["yaw"]

func _shot_seed(id: String, seq: int) -> int:
	return hash(id) * 31 + seq * 7919

## `held`: ticks the trigger was held, which only a charged weapon asks about.
func _fire(id: String, c: Dictionary, b: MoveBody, pv: Dictionary, wid: String, spec: Dictionary, inp: MoveInput, held: int = 0) -> void:
	var is_gun: bool = spec["slot"] != "melee"
	var charge := 0.0
	if is_gun:
		if c["ammo"] <= 0:
			if c["reserve"] > 0:
				_start_reload(c, pv, spec)
			elif not _replaying:
				dry_fired.emit(id)
			return
		var takes := 1
		if spec.has("charged") and float(held) * TICK >= float(spec["charged"]["from"]) - 0.001:
			# The rail takes two cells; a last one alone fires at its share of the power
			var full_cost := int(spec["charged"]["cells"])
			takes = mini(int(c["ammo"]), full_cost)
			charge = 1.0 if takes == full_cost else float(spec["charged"]["short"])
			spec = spec.merged(spec["charged"], true) # (as WeaponDB.shot_spec, with what the class does to it)
		c["ammo"] -= takes
	var silent: bool = spec.get("silent", false)
	pv["fire_cd"] = float(spec["cycle_time"]) - float(spec.get("land", 0.0)) # (a heavy cut's wait began at its click)
	c["spawn_shield"] = 0.0
	if not silent:
		c["shot_tick"] = tick # (what bots hear)
	if authority and is_gun and not silent and not map.perches.is_empty():
		_startle_birds(c["pos"], id)

	var origin: Vector3 = c["pos"] + Vector3(0, MoveSim.eye_height(b), 0)
	# The shot goes where the reticle is, and in a long-held scope the reticle is what moves
	var sway := MatchManager.sway_of(c)
	var aim := MoveSim.forward_dir(c["yaw"] + sway.x, c["pitch"] + sway.y)
	var spread := WeaponDB.get_shot_spread(wid, c["ads_progress"], c["move_state"], b.speed_xz(), c["crouching"])
	var dir := WeaponDB.apply_spread(aim, spread, _shot_seed(id, inp.seq))
	map.trace_bullet(origin, dir, spec["range_m"], spec["wall_penetration"])
	var stop := map.tr_stop
	var info := {"walls": [], "stop_look": "", "stop_normal": Vector3.ZERO, "hit_id": "", "zone": "", "headshot": false, "predicted": not authority,
		"charge": charge, "silent": silent, "pos": c["pos"], "yaw": c["yaw"], "pitch": c["pitch"], "ads": c["ads_progress"]}
	if map.tr_stop_box >= 0 and not spec.has("stick_sec"): # (a slow bolt falls on the way: `bullet_landed` says where it ends)
		info["stop_look"] = map.box_look[map.tr_stop_box]
		if map._ray_box(map.tr_stop_box, origin.x, origin.y, origin.z, dir.x, dir.y, dir.z, spec["range_m"]):
			info["stop_normal"] = Vector3(map._rb_nx, map._rb_ny, map._rb_nz)

	# How the shooter was handling the weapon when the trigger was pulled: what a kill with this shot is called
	var scoped := WeaponDB.is_scoped(wid)
	var style := {
		"noscope": scoped and c["ads_progress"] < WeaponDB.SCOPE_IN * 0.6,
		"quickscope": scoped and c["ads_progress"] >= WeaponDB.SCOPE_IN * 0.6 and pv["ads_held"] <= float(spec["ads_time"]) + WeaponDB.QUICKSCOPE_WINDOW_SEC,
		"melee": not is_gun,
		"midair": c["move_state"] == "airborne" or str(c["move_state"]).begins_with("wallrun"),
		"wallrun": str(c["move_state"]).begins_with("wallrun"),
		"slide": c["move_state"] == "sliding",
		"scope_s": float(pv["ads_held"]),
		"charge": charge,
	}
	if spec.has("land"):
		style["heavy"] = true
		info["heavy"] = true
	var speed: float = spec.get("muzzle_speed", 0.0)
	info["speed"] = speed
	info["gravity"] = WeaponDB.BULLET_GRAVITY if speed > 0.0 else 0.0

	if not authority:
		# Prediction: the shooter sees the shot at once; who it hit comes from the host
		if not _replaying:
			_fill_walls(info, origin, dir, stop)
			shot_fired.emit(id, wid, origin, origin + dir * stop, info)
			if speed > 0.0:
				_launch(id, wid, origin, dir * speed)
		return

	var rewind := inp.view_tick if (c["peer"] > 1) else -1.0
	if speed > 0.0:
		_fill_walls(info, origin, dir, stop)
		_emit("shot_fired", [id, wid, origin, origin + dir * stop, info], id if c["peer"] > 1 else "")
		_launch(id, wid, origin, dir * speed, rewind, style)
		return

	var hit_id := ""
	var hit_zone := HitShapes.BODY
	var hit_dist := stop
	var walls := map.tr_walls.duplicate()
	for tid: String in combatants.keys():
		var target: Dictionary = combatants[tid]
		if not _can_damage(id, target):
			continue
		# Cheap reject before building shapes: the target's middle must be near the line
		var rel: Vector3 = target["pos"] + Vector3(0, 0.9, 0) - origin
		var along := rel.dot(dir)
		if along < -3.0 or along > hit_dist + 3.0 or (rel - dir * along).length() > 12.0:
			continue
		if HitShapes.raycast(shapes_at(tid, rewind), origin, dir, hit_dist, spec["hitbox_pad"]):
			hit_dist = HitShapes.hit_t
			hit_id = tid
			hit_zone = HitShapes.hit_zone

	if hit_id != "":
		var crossed := 0
		for w in walls:
			if w < hit_dist:
				crossed += 1
		info["hit_id"] = hit_id
		info["zone"] = HitShapes.zone_name(hit_zone)
		info["headshot"] = hit_zone == HitShapes.HEAD
		if spec.has("damage_behind") and cos(inp.yaw - _yaw_at(hit_id, rewind)) > BEHIND_COS:
			style["behind"] = true
			info["behind"] = true
		if rewind >= 0.0:
			style["rewind"] = clampf(float(tick) - rewind, 0.0, float(MAX_REWIND_TICKS))
		_land_hit(id, wid, spec, hit_id, hit_zone, crossed, hit_dist, style, origin, dir)
	_fill_walls(info, origin, dir, hit_dist)
	_emit("shot_fired", [id, wid, origin, origin + dir * hit_dist, info], id if c["peer"] > 1 else "")

## A round that flies: it leaves now and lands when it gets there (see _advance_bullet).
func _launch(id: String, wid: String, origin: Vector3, vel: Vector3, rewind: float = -1.0, style: Dictionary = {}) -> void:
	var bl := {"id": _seq, "owner": id, "weapon": wid, "pos": origin, "vel": vel, "from": origin, "age": 0,
		"rewind": rewind, "budget": float(WeaponDB.get_spec(wid)["wall_penetration"]), "crossed": 0, "travelled": 0.0, "style": style}
	_seq += 1
	bullets.append(bl)
	if _advance_bullet(bl, TICK):
		bullets.erase(bl)

## Birds near something loud (a sprint, a landing, a shot) lift off, for everyone to see and hear, and come back later.
func _startle_birds(pos: Vector3, by_id: String) -> void:
	for i in map.perches.size():
		if not birds.has(i) and map.perches[i].distance_squared_to(pos) < BIRDS_RADIUS_M * BIRDS_RADIUS_M:
			_emit("birds_flushed", [i, map.perches[i], by_id])

func _step_birds(dt: float) -> void:
	for i: int in birds.keys():
		birds[i] = float(birds[i]) - dt
		if birds[i] <= 0.0:
			_emit("birds_returned", [i])

## A shot has reached a player: the damage, and what the hit is called.
func _land_hit(id: String, wid: String, spec: Dictionary, hit_id: String, hit_zone: int, crossed: int, dist: float, style: Dictionary, origin: Vector3, dir: Vector3) -> void:
	var power: float = style["charge"] if style["charge"] > 0.0 else 1.0
	var dmg := roundi(WeaponDB.damage_at(spec, HitShapes.zone_name(hit_zone), dist) * pow(WeaponDB.WALLBANG_DAMAGE_MULT, crossed) * power)
	if style.get("behind", false):
		dmg = spec["damage_behind"]
	var full := style.duplicate()
	full["headshot"] = hit_zone == HitShapes.HEAD
	full["wallbang"] = crossed > 0
	full["longshot"] = spec["slot"] != "melee" and dist > WeaponDB.LONGSHOT_M
	var killed := _apply_damage(id, hit_id, dmg, wid, full, origin, HitShapes.zone_name(hit_zone), dir)
	if combatants.has(id) and not combatants[id]["is_bot"]:
		_emit_to(id, "hit_confirmed", [hit_id, dmg, killed, full])

## One step of a round's flight: forward at its speed, falling a little, through what it can pierce.
## True when it has landed (a player, a wall too thick, or the end of its range).
func _advance_bullet(bl: Dictionary, dt: float) -> bool:
	var spec := WeaponDB.get_spec(bl["weapon"])
	var p0: Vector3 = bl["pos"]
	var v: Vector3 = bl["vel"]
	var seg := v * dt + Vector3(0, -0.5 * WeaponDB.BULLET_GRAVITY * dt * dt, 0)
	bl["vel"] = v + Vector3(0, -WeaponDB.BULLET_GRAVITY * dt, 0)
	var reach := minf(seg.length(), float(spec["range_m"]) - float(bl["travelled"]))
	if reach <= 0.001:
		return true
	var dir := seg.normalized()
	# A wall entered on this step is finished on this step, so no step ever starts inside one
	for again in 4:
		map.trace_bullet(p0, dir, reach, bl["budget"])
		var far := reach
		for e in map.tr_exits:
			far = maxf(far, e + 0.02)
		if far <= reach + 1e-6:
			break
		reach = far
	var stop := map.tr_stop
	var stop_box := map.tr_stop_box
	var walls := map.tr_walls.duplicate()
	var exits := map.tr_exits.duplicate()
	var info := {"hit_id": "", "zone": "", "headshot": false, "stop_look": "", "stop_normal": Vector3.ZERO, "walls": []}
	if stop_box >= 0:
		info["stop_look"] = map.box_look[stop_box]
		if map._ray_box(stop_box, p0.x, p0.y, p0.z, dir.x, dir.y, dir.z, reach + 0.1):
			info["stop_normal"] = Vector3(map._rb_nx, map._rb_ny, map._rb_nz)
	_fill_walls(info, p0, dir, stop)

	# Players: judged where the shooter saw them, moved on by the time the bullet has been flying
	var owner: String = bl["owner"]
	var at_tick: float = float(bl["rewind"]) + float(bl["age"]) if float(bl["rewind"]) >= 0.0 else -1.0
	var hit_id := ""
	var hit_zone := HitShapes.BODY
	var hit_dist := stop
	for tid: String in combatants.keys() if authority else []: # (whom it hit is the host's word)
		var target: Dictionary = combatants[tid]
		if not _can_damage(owner, target):
			continue
		var rel: Vector3 = target["pos"] + Vector3(0, 0.9, 0) - p0
		var along := rel.dot(dir)
		if along < -3.0 or along > hit_dist + 3.0 or (rel - dir * along).length() > 12.0:
			continue
		if HitShapes.raycast(shapes_at(tid, at_tick), p0, dir, hit_dist, spec["hitbox_pad"]):
			hit_dist = HitShapes.hit_t
			hit_id = tid
			hit_zone = HitShapes.hit_zone
	var passed := 0
	var used := 0.0
	for k in walls.size():
		if walls[k] < hit_dist:
			passed += 1
			used += exits[k] - walls[k]
	if hit_id != "":
		info["hit_id"] = hit_id
		info["zone"] = HitShapes.zone_name(hit_zone)
		info["headshot"] = hit_zone == HitShapes.HEAD
		var hit_style: Dictionary = bl["style"].duplicate()
		hit_style["rewind"] = clampf(float(tick) - at_tick, 0.0, float(MAX_REWIND_TICKS)) if at_tick >= 0.0 else 0.0
		_land_hit(owner, bl["weapon"], spec, hit_id, hit_zone, int(bl["crossed"]) + passed, float(bl["travelled"]) + hit_dist,
			hit_style, bl["from"], dir)
	bl["crossed"] = int(bl["crossed"]) + passed
	bl["budget"] = float(bl["budget"]) - used
	bl["travelled"] = float(bl["travelled"]) + hit_dist
	bl["pos"] = p0 + dir * hit_dist
	bl["age"] = int(bl["age"]) + 1
	if hit_id != "" or stop_box >= 0 or float(bl["travelled"]) >= float(spec["range_m"]) - 0.001:
		info["dir"] = dir
		if authority:
			_emit("bullet_landed", [owner, bl["weapon"], bl["pos"], info])
		return true
	return false

func _step_bullets(dt: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		if _advance_bullet(bullets[i], dt):
			bullets.remove_at(i)

func _fill_walls(info: Dictionary, origin: Vector3, dir: Vector3, upto: float) -> void:
	for k in map.tr_walls.size():
		if map.tr_walls[k] < upto:
			info["walls"].append({"enter": origin + dir * map.tr_walls[k], "exit": origin + dir * map.tr_exits[k], "look": map.box_look[map.tr_wall_boxes[k]]})

## Kept from the first build: hurt someone from outside the simulation (host only).
func register_damage(attacker_id: String, victim_id: String, amount: int, weapon_id: String, hit_zone: String, _distance_m: float, _tags: Array, killer_pos: Vector3) -> bool:
	if not authority or not active or not combatants.has(victim_id) or not are_enemies(attacker_id, victim_id):
		return false
	return _apply_damage(attacker_id, victim_id, amount, weapon_id, {}, killer_pos, hit_zone)

func _apply_damage(attacker_id: String, victim_id: String, amount: int, weapon: String, style: Dictionary, from_pos: Vector3, zone: String, dir: Vector3 = Vector3.ZERO) -> bool:
	var victim: Dictionary = combatants[victim_id]
	if not victim["alive"] or phase == "round_end" or phase == "match_end":
		return false # once it is over nothing counts any more, not even fire
	var attacker: Dictionary = combatants.get(attacker_id, {})
	var pv: Dictionary = _priv[victim_id]
	var hp_before := int(victim["hp"])
	victim["hp"] = maxi(0, int(victim["hp"]) - amount)
	if not attacker.is_empty() and attacker_id != victim_id:
		pv["contributors"][attacker_id] = int(pv["contributors"].get(attacker_id, 0)) + amount
	if dir == Vector3.ZERO:
		dir = (victim["pos"] + Vector3(0, 1, 0) - from_pos).normalized()
	var killed: bool = victim["hp"] <= 0
	_emit("player_hit", [victim_id, attacker_id, amount, zone, dir, killed, weapon])
	if not victim["is_bot"]:
		_emit_to(victim_id, "local_player_hit", [{"attacker_id": attacker_id, "amount": amount, "zone": zone,
			"headshot": style.get("headshot", false), "wallbang": style.get("wallbang", false), "from": from_pos}])
	if not killed:
		return false

	victim["alive"] = false
	_hands_off(victim, pv)
	victim["respawn_timer"] = FFA_BOT_RESPAWN_SEC if victim["is_bot"] else (1.2 if mode == "freeplay" else FFA_MAX_RESPAWN_SEC)
	victim["deaths"] += 1
	victim["planting"] = 0.0
	victim["defusing"] = 0.0
	if bomb["defuser_id"] == victim_id:
		bomb["defuser_id"] = ""
		bomb["defuse_progress"] = 0.0
	if victim["has_bomb"]:
		victim["has_bomb"] = false
		_drop_bomb_at(victim["pos"])
	if weapon != "fall": # No floating pickups below the level.
		_drop_weapon_from(victim, victim["pos"] + Vector3(sin(float(victim["yaw"])) * 0.35, 0.0, cos(float(victim["yaw"])) * 0.35))
	victim["kill_streak"] = 0
	victim["streak_score"] = 0
	victim["overdrive"] = 0.0

	var is_weapon := WeaponDB.WEAPONS.has(weapon)
	var weapon_name: String = WeaponDB.WEAPONS[weapon]["name"] if is_weapon else {"molly": "Molly", "zone": "Ash", "fall": "Fall"}.get(weapon, "Bomb")
	var real_kill := not attacker.is_empty() and attacker_id != victim_id
	# Trick bonus: every trick in the shot adds its share, up to the cap. Cash in Search and Destroy, score elsewhere.
	var bonus := 0
	for trick: String in WeaponDB.TRICK_BONUS:
		if style.get(trick, false):
			bonus += int(WeaponDB.TRICK_BONUS[trick])
	bonus = mini(bonus, WeaponDB.TRICK_BONUS_CAP) if real_kill else 0
	var kill_score := WeaponDB.KILL_SCORE + (bonus if mode != "snd" else 0)
	if mode == "oitc":
		victim["lives"] = maxi(0, int(victim["lives"]) - 1)
		if _is_blade(weapon):
			kill_score *= 2
		if real_kill:
			attacker["ammo"] = int(attacker["ammo"]) + 1
	if real_kill:
		attacker["kills"] += 1
		attacker["score"] += kill_score
		_give_money(attacker, (int(WeaponDB.WEAPONS[weapon]["kill_reward"]) if is_weapon else int(WeaponDB.MOLLY["kill_reward"]))
			+ (bonus if mode == "snd" else 0), "Kill, " + weapon_name)
		if attacker["alive"]: # (a bullet or a fire may still kill for somebody dead: that belongs to no life)
			attacker["kill_streak"] += 1
			attacker["best_streak"] = maxi(attacker["best_streak"], attacker["kill_streak"])
			_add_streak_score(attacker, int(WeaponDB.STREAK_POINTS["kill"]))
			_scavenge(attacker)
	# Assists: 40 damage or more from someone else
	for helper_id: String in pv["contributors"].keys():
		if helper_id == attacker_id or int(pv["contributors"][helper_id]) < 40 or not combatants.has(helper_id):
			continue
		var helper: Dictionary = combatants[helper_id]
		helper["assists"] += 1
		if helper["alive"]:
			_add_streak_score(helper, int(WeaponDB.STREAK_POINTS["assist"]))

	var tags: Array[String] = []
	if style.get("headshot", false): tags.append("HEADSHOT")
	if style.get("wallbang", false): tags.append("WALLBANG")
	if style.get("quickscope", false): tags.append("QUICKSCOPE")
	if style.get("noscope", false): tags.append("NOSCOPE")
	if style.get("melee", false): tags.append("MELEE")
	if style.get("longshot", false): tags.append("LONGSHOT")
	# How the shooter was moving when the trigger was pulled
	if style.get("wallrun", false): tags.append("WALLRUN")
	elif style.get("midair", false): tags.append("MIDAIR")
	elif style.get("slide", false): tags.append("SLIDE")
	var entry := {
		"killer_id": attacker_id if real_kill else "", "killer": attacker.get("name", "BOMB") if real_kill else ("BOMB" if weapon == "bomb" else victim["name"]),
		"killer_team": attacker.get("team", "attack"),
		"victim_id": victim_id, "victim": victim["name"], "victim_team": victim["team"],
		"weapon_id": weapon, "weapon": weapon_name, "headshot": style.get("headshot", false), "tags": tags,
		"distance": from_pos.distance_to(victim["pos"]), "killer_pos": attacker.get("pos", from_pos), "tick": tick,
		"time": Time.get_ticks_msec() / 1000.0,
		"zone": zone, "from": from_pos, "to": victim["pos"] + Vector3(0, 1.6 if zone == "head" else 1.1, 0),
		"bonus": bonus, "score": kill_score, "scope_s": style.get("scope_s", 0.0), "victim_bot": victim["is_bot"],
		"rewind": float(style.get("rewind", 0.0)),
	}
	entry["medals"] = _kill_medals(attacker_id, entry, style, hp_before >= 100 and is_weapon and not _is_blade(weapon)) if real_kill else []
	if real_kill:
		_round_last_kill = entry
	_roster_dirty = true
	_emit("kill_logged", [entry])
	for medal: String in entry["medals"]:
		_emit("medal_earned", [medal, attacker_id])
	var life := mini(int(attacker["kill_streak"]), 31) if real_kill else 0 # (past thirty every kill is Unstoppable)
	if MILESTONES.has(life):
		_emit("milestone_reached", [life, attacker_id])
	_note_clutch()

	if mode == "ffa" and real_kill and not map.tide_zones.is_empty() and attacker["kills"] >= int(config["ffa_kills"]) - int(config["tide_kills_left"]):
		_set_map_change("tide", true)
	if mode == "ffa" and phase == "live" and real_kill and attacker["kills"] >= int(config["ffa_kills"]):
		_begin_outro(attacker_id, attacker["name"], "kills", "First to %d kills" % int(config["ffa_kills"]), true)
	_oitc_check()
	state_changed.emit()
	return true

## Host: the medals of one kill.
func _kill_medals(id: String, e: Dictionary, style: Dictionary, one_shot: bool) -> Array[String]:
	var got: Array[String] = []
	var gun: bool = WeaponDB.WEAPONS.has(e["weapon_id"]) and not _is_blade(e["weapon_id"])
	if one_shot: got.append("one_shot")
	for pair: Array in [["headshot", "headshot"], ["wallbang", "wallbang"], ["noscope", "noscope"], ["quickscope", "quickscope"],
			["wallrun", "wallrun_kill"]]:
		if style.get(pair[0], false): got.append(pair[1])
	if style.get("midair", false) and not style.get("wallrun", false): got.append("airborne")
	if gun and float(e["distance"]) > LONGSHOT_MEDAL_M: got.append("longshot")
	if gun and smoke_blocks(e["from"], e["to"]): got.append("through_smoke")
	var m: Array = _medal["multi"].get(id, [0, -99999])
	var n: int = int(m[0]) + 1 if tick - int(m[1]) <= int(MULTI_KILL_SEC * 60.0) else 1
	_medal["multi"][id] = [n, tick]
	if n == 2: got.append("double")
	if n == 3: got.append("triple")
	if not _medal["blood"]:
		_medal["blood"] = true
		got.append("first_blood")
	return got

## Host, Search and Destroy: who is left alone against two or more. Winning the round from there is a clutch.
func _note_clutch() -> void:
	if mode != "snd" or phase == "round_end" or phase == "match_end":
		return
	for team: String in ["attack", "defense"]:
		var mine: Array[String] = []
		var foes := 0
		for cid: String in combatants:
			if combatants[cid]["alive"]:
				if combatants[cid]["team"] == team: mine.append(cid)
				else: foes += 1
		if mine.size() == 1 and foes >= 2 and not _medal["clutch"].has(team):
			_medal["clutch"][team] = mine[0]

func _on_kill_logged(entry: Dictionary) -> void:
	kill_feed.push_front(entry)
	if kill_feed.size() > 6:
		kill_feed.pop_back()
	if authority:
		BotBrain.note_death(self, str(entry.get("victim_id", "")), str(entry.get("killer_id", "")), entry.get("killer_pos", Vector3.ZERO))
	# (the moment the body fell here, a lost packet or two before this one perhaps)
	var fell: Array = _died_at.get(entry["victim_id"], [])
	_died_at[entry["victim_id"]] = [fell[0] if not fell.is_empty() and fell[1] == -1 else _rec_next(), entry["tick"]]
	if not authority and combatants.has(entry["victim_id"]):
		combatants[entry["victim_id"]]["dead_tick"] = entry["tick"]
	if profile_path != "" and mode != "freeplay":
		if entry["victim_id"] == local_id:
			_life_tricks = 0
		elif entry["killer_id"] == local_id:
			_profile_kill(entry)
	if entry["victim_id"] == local_id:
		if playback["active"] and playback["kind"] == "killcam":
			stop_playback()
		_my_death = entry
		local_player_died.emit(entry["killer"], entry["weapon"], entry["distance"], entry["killer_pos"], entry["tags"])
		killcam_in.emit(KILLCAM_WAIT_SEC if entry["killer_id"] != "" else 0.0, entry)

# ---------------------------------------------------------------------------------------------
# Grenades
# ---------------------------------------------------------------------------------------------

const THROW_RELEASE_SEC := 0.20 # from the left click to the throwable leaving the hand (the arm's swing)
const THROW_WIND_SEC := 0.115   # pulling back while holding left click (Body.gd throw 0.10 -> 0.215)
const THROW_RELEASE_MIN_SEC := 0.085 # forward snap after full wind (Body.gd throw 0.215 -> 0.30)
const THROW_SPEED := {"flash": 19.5, "smoke": 16.0, "molly": 19.5} # m/s
const THROW_LIFT := 3.4        # m/s upwards on top of where the thrower looks
const THROW_FUSE_SEC := {"flash": 1.35, "smoke": 1.3, "molly": 2.0} # a molly breaks on the first floor before that
const NADE_KEYS := {"molly": "mollies", "flash": "flashes", "smoke": "smokes"}

## A throwable's key brings it into the hand; a left click throws it, once, in full; then the weapon is back.
## The right click does nothing meanwhile. The same key or a weapon key puts it away unspent.
## Bots do not fiddle: their key is the whole throw.
func _step_throw(id: String, c: Dictionary, b: MoveBody, pv: Dictionary, inp: MoveInput, dt: float, busy: bool) -> void:
	var click: bool = inp.fire_pressed or (inp.fire and not pv["fire_was"])
	pv["fire_was"] = inp.fire
	if not inp.fire and pv["nade_fly"] <= 0.0:
		pv["fire_block"] = false # the click that threw does not turn into a shot: the button has to come up first
	if not inp.ads and pv["nade_fly"] <= 0.0:
		pv["ads_block"] = false
	if pv["nade_fly"] > 0.0:
		pv["nade_fly"] -= dt
		if pv["nade_fly"] <= 1e-6:
			pv["nade_fly"] = 0.0
			_throw_grenade(id, c, b, pv["nade_type"])
		return
	if busy:
		return
	var want: String = inp.throw_grenade
	if want != "" and int(c.get(NADE_KEYS.get(want, ""), 0)) > 0:
		if pv["brain"] != null:
			_start_throw(id, c, pv, want)
			return
		pv["last_item"] = c["nade"] if c["nade"] != "" else str(c["active_slot"])
		c["nade"] = "" if c["nade"] == want else want
		c["nade_wind"] = 0.0
		_hands_off(c, pv)
		return
	if c["nade"] != "":
		if float(c["nade_wind"]) > 0.0:
			if inp.fire:
				pv["fire_block"] = true
				c["nade_wind"] = minf(1.0, float(c["nade_wind"]) + dt / THROW_WIND_SEC)
			else:
				_start_throw(id, c, pv, c["nade"], float(c["nade_wind"]))
		elif click:
			pv["fire_block"] = true
			pv["ads_block"] = inp.ads # a right button held all along is no aim either
			c["nade_wind"] = clampf(dt / THROW_WIND_SEC, 0.001, 1.0)

func _start_throw(id: String, c: Dictionary, pv: Dictionary, type: String, wind: float = 0.0) -> void:
	if c["nade"] != "":
		pv["last_item"] = type
	c["nade"] = ""
	c["nade_wind"] = 0.0
	pv["nade_fly"] = maxf(THROW_RELEASE_MIN_SEC, THROW_RELEASE_SEC - THROW_WIND_SEC * clampf(wind, 0.0, 1.0))
	pv["nade_type"] = type
	if authority:
		_emit("throw_started", [id, type], id if c["peer"] > 1 else "")
	elif not _replaying:
		throw_started.emit(id, type)

func _throw_grenade(id: String, c: Dictionary, b: MoveBody, type: String) -> void:
	var key: String = NADE_KEYS.get(type, "")
	if key == "" or c[key] <= 0:
		return
	c[key] -= 1
	if not authority:
		return
	var launch := grenade_launch(c["pos"], b, c["yaw"], c["pitch"], type)
	# Flash and smoke go off on a timer. A molly breaks on the first floor it meets (walls only bounce it),
	# or in the air if it finds none in two seconds.
	var g := {"id": _seq, "type": type, "owner": id, "team": c["team"], "pos": launch["origin"], "vel": launch["vel"],
		"resting": false, "remaining": THROW_FUSE_SEC[type], "active": false, "radius": 0.0}
	_seq += 1
	grenades.append(g)
	_roster_dirty = true
	_emit("grenade_thrown", [g["id"], type, id, g["pos"]])

## Where a throwable leaves the hand of someone standing at `pos`, and how fast. The throw and its preview both ask
## here, so the line on the screen cannot come apart from the flight.
func grenade_launch(pos: Vector3, body: MoveBody, yaw: float, pitch: float, type: String) -> Dictionary:
	var dir := MoveSim.forward_dir(yaw, pitch)
	var speed: float = THROW_SPEED[type]
	return {"origin": pos + Vector3(dir.x * 0.55, MoveSim.eye_height(body) - 0.1, dir.z * 0.55),
		"vel": Vector3(dir.x * speed + body.vx * 0.35, dir.y * speed + THROW_LIFT, dir.z * speed + body.vz * 0.35)}

## The whole flight of a throwable that would leave the hand now, stepped as _step_grenades() steps the real one: `points`
## one a tick, `bounces` where it strikes something (`at`: on the way to that point), and how it ends. {} without a player,
## a map or such a throwable.
## A look or a place of the caller's own (between two ticks, say) goes before the player's.
func predict_throw(id: String, type: String, yaw_override: float = NAN, pitch_override: float = NAN, pos_override: Vector3 = Vector3.INF) -> Dictionary:
	var c: Dictionary = combatants.get(id, {})
	var body: MoveBody = _bodies.get(id)
	if c.is_empty() or body == null or map == null or not THROW_SPEED.has(type):
		return {}
	var launch := grenade_launch(pos_override if pos_override.is_finite() else c["pos"], body, \
		c["yaw"] if is_nan(yaw_override) else yaw_override, \
		clampf(c["pitch"] if is_nan(pitch_override) else pitch_override, -1.48, 1.48), type)
	var sim := {"pos": launch["origin"], "vel": launch["vel"], "resting": false, "floor_hit": false}
	var points := PackedVector3Array([sim["pos"]])
	var bounces: Array[Dictionary] = []
	var left: float = THROW_FUSE_SEC[type]
	while left > 0.0 and not sim["resting"] and not (type == "molly" and sim["floor_hit"]):
		var from: Vector3 = sim["pos"]
		var way: Vector3 = (sim["vel"] - Vector3(0.0, MapData.BALL_GRAVITY * TICK, 0.0)) * TICK
		left -= TICK
		if map.step_ball(sim, TICK) > 0.0:
			var hit := {"pos": sim["pos"], "normal": map.hit_normal(), "at": points.size()}
			var dir := way.normalized()
			if map.sweep_point(from.x, from.y, from.z, dir.x, dir.y, dir.z, way.length(), MapData.BALL_RADIUS):
				hit["pos"] = from + dir * map.hit_dist # the wall itself: by the end of the tick it is on its way back
			bounces.append(hit)
		points.append(sim["pos"])
	var end: Vector3 = sim["pos"]
	var landed: bool = sim["resting"] or sim["floor_hit"]
	if type == "molly": # (burns on the floor it broke over, as in _detonate_grenade())
		var floor_y := map.floor_below(end + Vector3(0, 0.3, 0))
		if floor_y != -INF and end.y - floor_y <= 3.0:
			end.y = floor_y
			landed = true
	return {"points": points, "bounces": bounces, "end_pos": end, "airburst": not landed,
		"end_normal": Vector3.UP if landed or bounces.is_empty() else bounces[-1]["normal"],
		"radius": {"smoke": 4.8, "molly": 3.2, "flash": 0.55}[type]}

func _step_grenades(dt: float) -> void:
	for i in range(grenades.size() - 1, -1, -1):
		var g: Dictionary = grenades[i]
		g["remaining"] -= dt
		if not g["active"]:
			var bounce := map.step_ball(g, dt)
			if bounce > 0.0:
				_emit("grenade_bounced", [g["id"], g["pos"], bounce])
			if g["remaining"] <= 0.0 or (g["type"] == "molly" and g.get("floor_hit", false)):
				_detonate_grenade(g)
				if not g["active"]:
					grenades.remove_at(i)
		elif g["type"] == "molly":
			if not _step_fire(g, dt):
				grenades.remove_at(i)
		else:
			g["radius"] = minf(4.8, g["radius"] + dt * 7.5)
			_drift_smoke(g, dt)
			if g["remaining"] <= 0.0:
				grenades.remove_at(i)

## Smoke goes with the wind: along it in the open, along a wall it meets, never through one. Out in the open
## the wind also pulls it apart sooner than in an alley.
func _drift_smoke(g: Dictionary, dt: float) -> void:
	var step := wind * dt
	var d := step.length()
	var p: Vector3 = g["pos"]
	if d > 1e-6:
		if map.raycast(p, step / d, d + 1.0):
			# A wall ahead: only the part of the wind that runs along it moves the cloud
			var n := map.hit_normal()
			step -= n * step.dot(n)
			step.y = 0.0
			d = step.length()
			if d > 1e-6 and map.raycast(p, step / d, d + 1.0):
				d = 0.0
		if d > 1e-6:
			g["pos"] = p + step
	# How open the place is, looked at twice a second: free directions out of eight, six metres out
	if not g.has("open") or tick % 30 == 0:
		var free := 0
		for k in 8:
			var a := TAU * float(k) / 8.0
			if not map.raycast(g["pos"] + Vector3(0, 0.5, 0), Vector3(cos(a), 0.0, sin(a)), 6.0):
				free += 1
		g["open"] = float(free) / 8.0
	g["remaining"] -= dt * SMOKE_OPEN_THIN * clampf((float(g["open"]) - 0.5) * 2.0, 0.0, 1.0) * (wind.length() / WIND_SPEED)

func _in_smoke(p: Vector3) -> bool:
	for g in grenades:
		if g["type"] == "smoke" and g["active"] and p.distance_to(g["pos"]) < maxf(1.5, g["radius"]) * 0.95:
			return true
	return false

## True when these feet stand in a molly's fire.
func in_fire(feet: Vector3) -> bool:
	var r: float = WeaponDB.MOLLY["cell_radius"]
	for f: Dictionary in fires.values():
		for cell: Vector3 in f["cells"]:
			if absf(feet.x - cell.x) < r and absf(feet.z - cell.z) < r and feet.y - cell.y > -0.7 and feet.y - cell.y < 1.7 \
					and Vector2(feet.x - cell.x, feet.z - cell.z).length() < r:
				return true
	return false

## Fire creeps outward over the ground from where the bottle broke: a ring, then a second. A wall stops it,
## a drop of more than a step stops it, smoke stops it.
func _spread_fire(g: Dictionary) -> void:
	var centre: Vector3 = g["cells"][0]
	var ring: int = g["ring"]
	g["ring"] = ring + 1
	var dist := 1.15 * float(ring)
	for k in 6:
		var ang := TAU * (float(k) + (0.5 if ring == 2 else 0.0)) / 6.0
		var at := centre + Vector3(cos(ang) * dist, 0.6, sin(ang) * dist)
		var floor_y := map.floor_below(at)
		if floor_y == -INF or absf(floor_y - centre.y) > 0.9:
			continue
		var cell := Vector3(at.x, floor_y, at.z)
		if not map.clear_line(centre + Vector3(0, 0.4, 0), cell + Vector3(0, 0.4, 0), 0.05) or _in_smoke(cell):
			continue
		g["cells"].append(cell)
	_emit("fire_updated", [g["id"], g["cells"], g["remaining"]])

## Fire that has reached a patch of dry growth runs across it, a cell at a time and twice as fast as over bare
## ground, and burns three seconds longer. When it is out the patch is scorched until the next round.
func _spread_in_dry_growth(g: Dictionary) -> void:
	var cells: PackedVector3Array = g["cells"]
	var zones: Dictionary = g.get("zones", {})
	var r: float = float(WeaponDB.MOLLY["cell_radius"]) * 1.2
	var added := false
	for i in cells.size():
		var z := map.burn_zone_at(cells[i])
		if z < 0 or scorched.has(z):
			continue
		if not zones.has(z):
			zones[z] = true
			g["remaining"] = float(g["remaining"]) + BURN_ZONE_EXTRA_SEC
			added = true
		if added or cells.size() >= BURN_ZONE_CELLS:
			continue
		for k in 4:
			var at := cells[i] + Vector3(r if k == 0 else (-r if k == 1 else 0.0), 0.6, r if k == 2 else (-r if k == 3 else 0.0))
			if map.burn_zone_at(at - Vector3(0, 0.6, 0)) != z:
				continue
			var floor_y := map.floor_below(at)
			if floor_y == -INF or absf(floor_y - cells[i].y) > 0.9:
				continue
			var cell := Vector3(at.x, floor_y, at.z)
			var taken := false
			for other in cells:
				if other.distance_squared_to(cell) < r * r * 0.5:
					taken = true
					break
			if taken or _in_smoke(cell):
				continue
			cells.append(cell)
			added = true
			break
	if added:
		g["zones"] = zones
		g["cells"] = cells
		_emit("fire_updated", [g["id"], cells, g["remaining"]])

func _fire_out(g: Dictionary) -> void:
	for z: int in g.get("zones", {}):
		if not scorched.has(z):
			_emit("zone_scorched", [z])

## One step of a burning molly. Returns false when it is out.
func _step_fire(g: Dictionary, dt: float) -> bool:
	if g["remaining"] <= 0.0:
		_fire_out(g)
		_emit("fire_updated", [g["id"], PackedVector3Array(), 0.0])
		return false
	g["spread_t"] += dt
	if g["ring"] <= 2 and g["spread_t"] >= 0.3 * float(g["ring"]):
		_spread_fire(g)
	if not map.burn_zones.is_empty():
		g["zone_t"] = float(g.get("zone_t", 0.0)) + dt
		if g["zone_t"] >= BURN_ZONE_SPREAD_SEC:
			g["zone_t"] = 0.0
			_spread_in_dry_growth(g)
	# Smoke puts fire out where it reaches
	var cells: PackedVector3Array = g["cells"]
	var kept := PackedVector3Array()
	for cell in cells:
		if not _in_smoke(cell):
			kept.append(cell)
	if kept.size() != cells.size():
		g["cells"] = kept
		_emit("fire_updated", [g["id"], kept, g["remaining"] if not kept.is_empty() else 0.0])
		if kept.is_empty():
			_fire_out(g)
			return false
	# Burn: a little at first, more the longer someone stays in it. Paid out four times a second.
	var m: Dictionary = WeaponDB.MOLLY
	var burn: Dictionary = g["burn"]
	var owner_id: String = g["owner"]
	for id: String in combatants.keys():
		var c: Dictionary = combatants[id]
		var allowed: bool = id == owner_id or config["friendly_fire"] or not combatants.has(owner_id) or are_enemies(owner_id, id)
		if not c["alive"] or c["spawn_shield"] > 0.0 or not allowed or not in_fire(c["pos"]):
			burn.erase(id)
			continue
		var st: Array = burn.get(id, [0.0, 0.0])
		st[0] += dt
		st[1] += lerpf(m["dps_start"], m["dps_full"], clampf(st[0] / float(m["ramp_sec"]), 0.0, 1.0)) * dt
		burn[id] = st
		if tick % 15 == 0 and st[1] >= 1.0:
			var dmg := int(st[1])
			st[1] -= float(dmg)
			_apply_damage(owner_id, id, dmg, "molly", {}, g["pos"], "leg", Vector3.UP)
	return true

func _detonate_grenade(g: Dictionary) -> void:
	var pos: Vector3 = g["pos"]
	if g["type"] == "smoke":
		g["active"] = true
		g["radius"] = 0.8
		g["remaining"] = WeaponDB.SMOKE_TIME_SEC
		g["vel"] = Vector3.ZERO
		_emit("explosion", ["smoke", pos, 4.8])
		return
	if g["type"] == "molly":
		var floor_y := map.floor_below(pos + Vector3(0, 0.3, 0))
		# Thrown into smoke, or burst in the air too high above any floor: it fizzles
		if _in_smoke(pos) or floor_y == -INF or pos.y - floor_y > 3.0:
			_emit("explosion", ["molly_fizzle", pos, 0.0])
			return
		g["active"] = true
		g["pos"] = Vector3(pos.x, floor_y, pos.z)
		g["vel"] = Vector3.ZERO
		g["remaining"] = float(WeaponDB.MOLLY["burn_time"])
		g["radius"] = 3.2
		g["cells"] = PackedVector3Array([g["pos"]])
		g["ring"] = 1
		g["spread_t"] = 0.0
		g["burn"] = {}
		_emit("explosion", ["molly", g["pos"], 3.2])
		_emit("fire_updated", [g["id"], g["cells"], g["remaining"]])
		return
	var fradius := 16.0
	_emit("explosion", ["flash", pos, fradius])
	for id: String in combatants.keys():
		var c: Dictionary = combatants[id]
		if not c["alive"]:
			continue
		var eye: Vector3 = c["pos"] + Vector3(0, MoveSim.eye_for(c["crouching"], c["move_state"] == "sliding"), 0)
		var diff := pos - eye
		var dist := diff.length()
		if dist > fradius or dist < 0.001:
			continue
		var dir := diff / dist
		if map.raycast(eye, dir, dist - 0.25):
			continue
		var facing := maxf(0.2, MoveSim.forward_dir(c["yaw"], c["pitch"]).dot(dir))
		c["flash_blind"] = minf(1.0, c["flash_blind"] + (1.0 - dist / fradius) * facing * 1.4)

## True when a smoke cloud stands between two points.
func smoke_blocks(from: Vector3, to: Vector3) -> bool:
	var seg := to - from
	var seg_len := seg.length()
	if seg_len < 0.01:
		return false
	var dir := seg / seg_len
	for g in grenades:
		if g["type"] != "smoke" or not g["active"] or g["radius"] <= 0.1:
			continue
		var proj := clampf((g["pos"] - from).dot(dir), 0.0, seg_len)
		if (from + dir * proj).distance_to(g["pos"]) < g["radius"] * 0.9:
			return true
	return false

# ---------------------------------------------------------------------------------------------
# Getters for the interface, the characters and the effects
# ---------------------------------------------------------------------------------------------

func get_ranked_scoreboard() -> Array:
	var arr := []
	for c: Dictionary in combatants.values():
		arr.append({"id": c["id"], "name": c["name"], "team": c["team"], "alive": c["alive"], "kills": c["kills"], "kill_streak": c["kill_streak"], "best_streak": c["best_streak"],
			"deaths": c["deaths"], "assists": c["assists"], "money": c["money"], "is_bot": c["is_bot"],
			"weapon": WeaponDB.get_spec(best_gun(c))["name"], "weapon_id": best_gun(c)})
	arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["kills"] > b["kills"] if a["kills"] != b["kills"] else a["deaths"] < b["deaths"])
	return arr

func get_alive_counts() -> Dictionary:
	var atk := 0
	var def := 0
	for c: Dictionary in combatants.values():
		if c["alive"]:
			if c["team"] == "attack": atk += 1
			elif c["team"] == "defense": def += 1
	return {"attack": atk, "defense": def}

func get_body(id: String) -> MoveBody:
	return _bodies.get(id)

## Puts a player somewhere (host or offline only): screenshot tools and tests.
func place(id: String, pos: Vector3) -> void:
	if not authority or not combatants.has(id):
		return
	_bodies[id].reset(pos)
	combatants[id]["pos"] = pos
	combatants[id]["vel"] = Vector3.ZERO
	_prev_pos[id] = pos
	_priv[id]["hist"].clear()

## Puts a full gun (or a blade) into a player's hand, free (host or offline only): free play, screenshot tools and tests.
func give_weapon(id: String, weapon_id: String) -> void:
	if not authority or not combatants.has(id) or not WeaponDB.WEAPONS.has(weapon_id):
		return
	if _is_blade(weapon_id):
		_give_blade(combatants[id], weapon_id, true)
	else:
		_give_gun(combatants[id], weapon_id, true)
	_roster_dirty = true

## Where to draw a player this frame: between the last two ticks for a simulated one, a little in the past for
## another player on a client, and with what is left of a correction eased in for the local player.
func get_view_pos(id: String) -> Vector3:
	return shown(id).get("pos", Vector3.ZERO) if playback["active"] else live_view_pos(id)

## The same for the match itself, whatever the screen is showing.
func live_view_pos(id: String) -> Vector3:
	if not combatants.has(id):
		return Vector3.ZERO
	var c: Dictionary = combatants[id]
	if not authority and id != local_id:
		return c.get("view_pos", c["pos"])
	var prev: Vector3 = _prev_pos.get(id, c["pos"])
	var cur: Vector3 = c["pos"]
	if prev.distance_squared_to(cur) > 9.0:
		return cur # a respawn, not a walk
	var p := prev.lerp(cur, tick_fraction())
	return p + _view_offset if (id == local_id and not authority) else p

## Whether the local player's side has Kite or EMP running right now.
func intel_active(kind: String) -> bool:
	var c: Dictionary = combatants.get(local_id, {})
	return not c.is_empty() and float(intel.get(c["team"], {}).get(kind, 0.0)) > 0.0

## Seconds of enemy EMP currently jamming this player's exo jetpack.
func emp_time_against(c: Dictionary) -> float:
	if c.is_empty():
		return 0.0
	var t: String = str(c.get("team", ""))
	if t == "attack":
		return float(intel["defense"].get("emp", 0.0))
	if t == "defense":
		return float(intel["attack"].get("emp", 0.0))
	return 0.0

func is_emp_jammed(c: Dictionary) -> bool:
	return emp_time_against(c) > 0.0

## Current viewer's M95 .50 thermal charge while scoped (0..1).
func local_thermal() -> float:
	var viewer_id := watched_id if watched_id != "" else local_id
	var v: Dictionary = shown(viewer_id)
	if v.is_empty() or not bool(v.get("alive", false)) or float(v.get("ads_progress", 0.0)) < WeaponDB.SCOPE_IN:
		return 0.0
	var wid := get_active_weapon(v)
	if not bool(WeaponDB.WEAPONS.get(wid, {}).get("thermal_scope", false)):
		return 0.0
	return clampf(float(v.get("thermal", 0.0)), 0.0, 1.0)

## 0..1 thermal highlight strength on `target_id` for the current viewer (enemies only, never allies).
func thermal_strength_for(target_id: String) -> float:
	var th := local_thermal()
	var active_from := float(WeaponDB.THERMAL["active_from"])
	if th < active_from:
		return 0.0
	var viewer_id := watched_id if watched_id != "" else local_id
	var target: Dictionary = combatants.get(target_id, {})
	if target.is_empty() or not bool(target.get("alive", false)) or not are_enemies(viewer_id, target_id):
		return 0.0
	return smoothstep(active_from, 1.0, th)

## Tracker: this machine's player sees that one through walls briefly after hitting them. Not in a killcam or replay.
func reveals(id: String) -> bool:
	return reveal_timers.has(id) and not playback["active"] and bool(combatants.get(id, {}).get("alive", false)) and are_enemies(local_id, id)

func local_combatant() -> Dictionary:
	return combatants.get(local_id, {})

# ---------------------------------------------------------------------------------------------
# Recording and playback: your killcam and the final one
# ---------------------------------------------------------------------------------------------
# Every machine with a screen keeps the last seconds of what it showed: everyone's place and pose thirty times a
# second, the throwables, the fires, and what was heard and seen in between. A playback draws that again; nothing is sent
# over the network and the match itself carries on underneath (the host keeps judging on the present, never on the playback).

const KILLCAM_WAIT_SEC := 1.5    # on your own death, before your killcam starts
const KILLCAM_BEFORE_SEC := 3.0  # of the killer's view before the kill
const KILLCAM_AFTER_SEC := 1.5   # and after it: the body falls and comes to rest
const KILLCAM_SPEED := 0.80      # slightly slowed approach
const KILLCAM_SLOW_SPEED := 0.40 # smooth slow-motion across the killing shot and impact
const KILLCAM_SLOW_BEFORE := 0.35
const KILLCAM_SLOW_AFTER := 0.60
const KILLCAM_SLOW_RAMP := 0.20
const REC_SEC := 48.0            # enough history for the slowed final killcam and defuse replays
const BULLET_CAM_LEAD_SEC := 1.5   # with the bullet cam: seconds of the screen in the killer's eyes before the shot
const BULLET_CAM_AFTER_SEC := 0.90 # and of the recording after the hit, which is all its slow motion gets through
const SHOT_LATE_TICKS := 12.0      # a client hears of a shot and of what it did at most this far apart, beyond its flight
## Heard and seen again in a playback, through `playback_event`. (`shot_fired` too, but as itself, with `info.replay`.)
const REPLAYED: Array[String] = ["player_hit", "throw_started", "heavy_started", "grenade_thrown", "grenade_bounced", "explosion", "bullet_landed"]

var _rec: Array = []         # [stamp, {id: what was shown of that player}, throwables, fires, rounds in the air], oldest first
var _rec_events: Array = []  # [stamp, signal, arguments]
var _rec_shot_pose: Dictionary = {} # shooter -> [pos, yaw, pitch, ads] captured at the exact 60 Hz shot tick
var _rec_clock: int = 0      # ticks this machine has drawn
var _died_at: Dictionary = {} # victim -> [stamp, host tick] of their last death
var _my_death: Dictionary = {} # the kill that took the local player last, as logged
var _pb_from: float = 0.0
var _pb_to: float = 0.0
var _pb_stamp: float = 0.0
var _pb_cache: Dictionary = {}
var _pb_at: int = 0
var _pb_lag: float = 0.0

## The present is not recorded while the final killcam runs: nobody plays then, and nothing may push its frames out.
func _recording() -> bool:
	return not dedicated and not (playback["active"] and playback["kind"] == "final")

## The stamp of the first frame that will show what is happening now. Events carry it, so that in a playback a body
## falls in the same instant as the recording says it is dead.
func _rec_next() -> float:
	return float((_rec_clock + 2) & ~1)

func _record() -> void:
	_rec_clock += 1
	if _rec_clock % 2 != 0 or not _recording():
		return
	var frame := {}
	for id: String in combatants:
		var c: Dictionary = combatants[id]
		var d := c.duplicate()
		d.erase("node")
		if not authority and id == local_id and c.has("srv_pos"):
			d["pos"] = c["srv_pos"]
			d["yaw"] = c["srv_yaw"]
			d["pitch"] = c["srv_pitch"]
		if _rec_shot_pose.has(id):
			var sp: Array = _rec_shot_pose[id]
			d["pos"] = sp[0]
			d["yaw"] = sp[1]
			d["pitch"] = sp[2]
			d["ads_progress"] = sp[3]
		frame[id] = d
	_rec_shot_pose.clear()
	var thrown: Array[Dictionary] = []
	for g in grenades:
		thrown.append(g.duplicate())
	_rec.append([float(_rec_clock), frame, thrown, fires.duplicate(true), bullets.map(func(bl: Dictionary) -> Dictionary: return bl.duplicate())])
	var oldest := float(_rec_clock) - REC_SEC / TICK
	while not _rec.is_empty() and _rec[0][0] < oldest:
		_rec.pop_front()
		if _pb_at > 0:
			_pb_at -= 1
	while not _rec_events.is_empty() and _rec_events[0][0] < oldest:
		_rec_events.pop_front()

func _record_event(sig: String, args: Array) -> void:
	if _recording() and not (sig == "shot_fired" and args[4].get("replay", false)):
		if sig == "shot_fired" and args[4].has("yaw"):
			_rec_shot_pose[args[0]] = [args[4]["pos"], args[4]["yaw"], args[4]["pitch"], args[4]["ads"]]
		_rec_events.append([_rec_next(), sig, args])

## True while the recording still has this player, who may have left the match by now.
func recorded(id: String) -> bool:
	return not _rec.is_empty() and (_rec[0][1].has(id) or _rec[-1][1].has(id))

## The local player's killcam. None once the round is over: that has the final one.
func start_killcam() -> bool:
	return phase != "round_end" and phase != "match_end" and _play_kill("killcam", _my_death)

## Smooth killcam speed: slightly slowed approach, easing to 0.40x slow-mo across the killing shot and impact.
static func _killcam_speed(t: float, hit_t: float) -> float:
	var lo := hit_t - KILLCAM_SLOW_BEFORE
	var hi := hit_t + KILLCAM_SLOW_AFTER
	var w := smoothstep(lo - KILLCAM_SLOW_RAMP, lo, t) * (1.0 - smoothstep(hi, hi + KILLCAM_SLOW_RAMP, t))
	return lerpf(KILLCAM_SPEED, KILLCAM_SLOW_SPEED, w)

## A kill again from this machine's own recording: through the killer's eyes, slowed smoothly across the killing shot.
func _play_kill(kind: String, kill: Dictionary) -> bool:
	var at: Array = _died_at.get(kill.get("victim_id", ""), [])
	if at.is_empty() or at[1] != kill["tick"]:
		return false # not seen here (joined since)
	var about := {}
	for k in KILL_KEYS:
		about[k] = kill[k]
	var from: float = at[0] - KILLCAM_BEFORE_SEC / TICK
	var to: float = at[0] + KILLCAM_AFTER_SEC / TICK
	if kind == "final":
		var shot := _killing_shot(kill, at[0])
		about["shot"] = shot
		about["bullet_cam"] = bullet_cam_takes.is_valid() and bool(bullet_cam_takes.call(bool(kill.get("match_over", false)), shot, mode))
		if about["bullet_cam"]:
			_part_shot(shot, kill["killer_id"], at[0])
			from = shot["stamp"]
			var left := BULLET_CAM_LEAD_SEC
			while left > 0.0:
				from -= 1.0
				left -= TICK / _killcam_speed(from * TICK, at[0] * TICK)
			to = at[0] + BULLET_CAM_AFTER_SEC / TICK
	return start_playback(kind, kill["killer_id"], from, to, KILLCAM_SPEED, about, at[0], true, float(kill.get("rewind", 0.0)))

## The shot behind a kill, out of this machine's own recording: `from` the killer's eye `to` the body as it is shown here,
## `walls` on the way, `hit_zone`, `distance`, `weapon_id`, `charge`, and when (`stamp`; `shot_t` once a playback has it).
## Empty when no round can be followed: a blade, a fire, a shot this machine never saw.
func _killing_shot(kill: Dictionary, hit: float) -> Dictionary:
	var wid: String = kill["weapon_id"]
	var frame := _rec.find_custom(func(f: Array) -> bool: return f[0] >= hit and f[1].has(kill["victim_id"]))
	if frame < 0 or not WeaponDB.WEAPONS.has(wid) or WeaponDB.WEAPONS[wid]["slot"] == "melee":
		return {}
	var body: Vector3 = _rec[frame][1][kill["victim_id"]]["pos"]
	var chest := body + Vector3(0, 1.1, 0)
	var fired: Array = []
	var landed := Vector3.INF
	var zone := "body"
	for e: Array in _rec_events:
		var a: Array = e[2]
		if e[1] == "player_hit" and a[0] == kill["victim_id"] and a[5] and absf(e[0] - hit) <= SHOT_LATE_TICKS:
			zone = a[3]
		elif e[1] == "bullet_landed" and a[0] == kill["killer_id"] and a[1] == wid and a[3]["hit_id"] == kill["victim_id"] and absf(e[0] - hit) <= SHOT_LATE_TICKS:
			landed = a[2]
		elif e[1] == "shot_fired" and a[0] == kill["killer_id"] and a[1] == wid and a[4].get("hit_id", "") in ["", kill["victim_id"]]:
			# The last one that can have got there by then, and that went their way
			var way: Vector3 = (a[3] - a[2]).normalized()
			var speed: float = a[4].get("speed", 0.0)
			var flight: float = chest.distance_to(a[2]) / speed / TICK if speed > 0.0 else 0.0
			var early: float = hit - e[0] - flight
			if early >= -SHOT_LATE_TICKS * 0.5 and early <= 1.0 / TICK and way.dot(chest - a[2]) > 0.0 and way.cross(chest - a[2]).length() < 3.0:
				fired = e
	if fired.is_empty():
		return {}
	var from: Vector3 = fired[2][2]
	var dir: Vector3 = (fired[2][3] - from).normalized()
	var info: Dictionary = fired[2][4]
	var to: Vector3 = landed if landed != Vector3.INF else (fired[2][3] if info.get("hit_id", "") != "" else from + dir * (dir.dot(chest - from) - 0.15)) # (a guest's own: not told where)
	# A shot is judged on where its shooter saw them. This screen may have them a step further on: onto the body it shows
	var beside := Vector2(to.x - body.x, to.z - body.z)
	if beside.length() > 0.4:
		beside = Vector2(from.x - body.x, from.z - body.z).normalized() * 0.15
		to = Vector3(body.x + beside.x, clampf(to.y, body.y + 0.2, body.y + 1.7), body.z + beside.y)
	var far := from.distance_to(to)
	return {"from": from, "to": to, "weapon_id": wid, "hit_zone": zone, "distance": far, "charge": info.get("charge", 0.0), "stamp": fired[0], "event": fired,
		"walls": info.get("walls", []).filter(func(w: Dictionary) -> bool: return from.distance_to(w["enter"]) < far - 0.05)}

## A round that is there in the tick it is fired leaves nothing to ride along with: the shot goes back to the frame before
## the hit, and the killer already stands in that one as they did when they pulled the trigger.
func _part_shot(shot: Dictionary, killer: String, hit: float) -> void:
	var then := _rec.find_custom(func(f: Array) -> bool: return f[0] >= shot["stamp"] and f[1].has(killer))
	if shot["stamp"] <= hit - 2.0 or then < 0:
		return
	for f: Array in _rec:
		if f[0] >= hit - 2.0 and f[0] < shot["stamp"] and f[1].has(killer):
			var c: Dictionary = _rec[then][1][killer].duplicate()
			c["alive"] = f[1][killer]["alive"]
			f[1][killer] = c
	shot["stamp"] = hit - 2.0
	shot["event"][0] = shot["stamp"]

## Plays the recording between two stamps (in ticks of this machine's clock) through `watch_id`'s eyes. `about` goes into
## `playback` as it is, `hit` is the stamp of the kill in it.
func start_playback(kind: String, watch_id: String, from: float, to: float, speed: float = 1.0, about: Dictionary = {}, hit: float = 0.0, slow_hit: bool = false, lag_ticks: float = 0.0) -> bool:
	# Someone who joined a moment ago is watched from their first frame on
	var first := _rec.find_custom(func(f: Array) -> bool: return f[0] >= from and f[1].has(watch_id))
	if first < 0 or to - _rec[first][0] < 6.0:
		return false
	_pb_from = _rec[first][0]
	_pb_to = to
	_pb_stamp = _pb_from
	_pb_at = first
	_pb_lag = clampf(lag_ticks, 0.0, float(MAX_REWIND_TICKS))
	_pb_cache.clear()
	var hit_t := (hit - _pb_from) * TICK
	playback = about.duplicate()
	playback.merge({"active": true, "kind": kind, "watch_id": watch_id, "t": 0.0, "duration": (to - _pb_from) * TICK,
		"speed": _killcam_speed(0.0, hit_t) if slow_hit else speed, "slow_hit": slow_hit, "hit_t": hit_t}, true)
	if not playback.get("shot", {}).is_empty():
		playback["shot"]["shot_t"] = (float(playback["shot"]["stamp"]) - _pb_from) * TICK
	playback_hold_t = hit_t - 0.1 * TICK if playback.get("bullet_cam", false) else INF
	playback_started.emit(kind, watch_id)
	return true

func stop_playback() -> void:
	if not playback["active"]:
		return
	playback["active"] = false
	bullet_cam_active = false
	playback_speed_override = -1.0
	playback_hold_t = INF
	_pb_cache.clear()
	playback_ended.emit(playback["kind"])

func _process(delta: float) -> void:
	_step_lobby(delta)
	if playback["active"]:
		advance_playback(delta)
	if active and not authority and auto_tick and _snap_buf.size() >= 2:
		_interpolate_others(Time.get_ticks_usec() / 1000000.0 / TICK + _tick_offset - INTERP_TICKS)

func advance_playback(delta: float) -> void:
	if playback_speed_override >= 0.0:
		playback["speed"] = playback_speed_override
	elif playback.get("slow_hit", false):
		playback["speed"] = _killcam_speed(float(playback["t"]), float(playback["hit_t"]))
	var before := _pb_stamp
	_pb_stamp = maxf(before, minf(_pb_stamp + delta / TICK * float(playback["speed"]), minf(_pb_to, _pb_from + playback_hold_t / TICK)))
	playback["t"] = (_pb_stamp - _pb_from) * TICK
	_pb_cache.clear()
	# What happened at that moment, again: the shots (sound, tracer, the weapon in the watcher's hands), the hits, the rest
	for e: Array in _rec_events:
		if e[0] <= before or e[0] > _pb_stamp:
			continue
		var args: Array = e[2]
		if e[1] == "shot_fired":
			var info: Dictionary = args[4].duplicate()
			info["replay"] = true
			info["ridden"] = playback.get("bullet_cam", false) and is_same(e, playback["shot"]["event"]) # BulletCam draws this one
			shot_fired.emit(args[0], args[1], args[2], args[3], info)
		else:
			playback_event.emit(e[1], args)
	# The final one holds its last picture until its step is over: all machines leave it together
	if playback["kind"] != "final" and (_rec.is_empty() or _pb_stamp >= _pb_to or _pb_stamp > float(_rec_clock)):
		stop_playback()

## The frame of the recording a playback is at.
func _pb_frame() -> Array:
	if _rec.is_empty():
		return [0.0, {}, [], {}, []]
	_pb_at = clampi(_pb_at, 0, _rec.size() - 1)
	while _pb_at < _rec.size() - 2 and _rec[_pb_at + 1][0] <= _pb_stamp:
		_pb_at += 1
	while _pb_at > 0 and _rec[_pb_at][0] > _pb_stamp:
		_pb_at -= 1
	return _rec[_pb_at]

## Throwables in the air and clouds, the fires and the rounds in flight, as the screen should show them: the recorded ones
## during a playback.
func shown_grenades() -> Array[Dictionary]:
	return _pb_frame()[2] if playback["active"] else grenades

func shown_fires() -> Dictionary:
	return _pb_frame()[3] if playback["active"] else fires

func shown_bullets() -> Array:
	if playback["active"] and playback.get("bullet_cam", false): # (the round the camera rides with is BulletCam's to draw)
		return _pb_frame()[4].filter(func(bl: Dictionary) -> bool: return bl["owner"] != playback["watch_id"])
	return _pb_frame()[4] if playback["active"] else bullets

func _pb_index_for(stamp: float) -> int:
	if _rec.is_empty():
		return 0
	var idx := clampi(_pb_at, 0, _rec.size() - 1)
	while idx > 0 and _rec[idx][0] > stamp:
		idx -= 1
	return idx

## A player as the screen should show them: the recording during a playback, the match otherwise.
## {} if there is no such player (or there was none at that moment).
func shown(id: String) -> Dictionary:
	if not playback["active"]:
		return combatants.get(id, {})
	if _pb_cache.has(id):
		return _pb_cache[id]
	var lo := _pb_frame()
	if id != playback["watch_id"] and _pb_lag > 0.01:
		var now_a: Dictionary = lo[1].get(id, {})
		if now_a.is_empty():
			_pb_cache[id] = now_a
			return now_a
		var target_stamp := maxf(float(_rec[0][0]), _pb_stamp - _pb_lag)
		var idx := _pb_index_for(target_stamp)
		var la: Array = _rec[idx]
		var lb: Array = _rec[mini(idx + 1, _rec.size() - 1)]
		var a2: Dictionary = la[1].get(id, now_a)
		var b2: Dictionary = lb[1].get(id, a2)
		var d2 := a2.duplicate()
		var span2: float = lb[0] - la[0]
		var f2 := clampf((target_stamp - la[0]) / span2, 0.0, 1.0) if span2 > 0.0 else 0.0
		if (a2["pos"] as Vector3).distance_squared_to(b2["pos"]) < 9.0:
			d2["pos"] = (a2["pos"] as Vector3).lerp(b2["pos"], f2)
		d2["yaw"] = lerp_angle(a2["yaw"], b2["yaw"], f2)
		d2["pitch"] = lerpf(a2["pitch"], b2["pitch"], f2)
		d2["ads_progress"] = lerpf(a2["ads_progress"], b2["ads_progress"], f2)
		d2["vel"] = (a2["vel"] as Vector3).lerp(b2["vel"], f2)
		d2["scope_time"] = lerpf(a2["scope_time"], b2["scope_time"], f2) if b2["scope_time"] > 0.0 else a2["scope_time"]
		d2["alive"] = now_a["alive"]
		_pb_cache[id] = d2
		return d2
	var hi: Array = _rec[mini(_pb_at + 1, _rec.size() - 1)]
	var a: Dictionary = lo[1].get(id, {})
	if a.is_empty():
		_pb_cache[id] = a
		return a
	var b: Dictionary = hi[1].get(id, a)
	var d := a.duplicate()
	var span: float = hi[0] - lo[0]
	var f := clampf((_pb_stamp - lo[0]) / span, 0.0, 1.0) if span > 0.0 else 0.0
	if (a["pos"] as Vector3).distance_squared_to(b["pos"]) < 9.0:
		d["pos"] = (a["pos"] as Vector3).lerp(b["pos"], f)
	d["yaw"] = lerp_angle(a["yaw"], b["yaw"], f)
	d["pitch"] = lerpf(a["pitch"], b["pitch"], f)
	d["ads_progress"] = lerpf(a["ads_progress"], b["ads_progress"], f)
	d["vel"] = (a["vel"] as Vector3).lerp(b["vel"], f)
	d["scope_time"] = lerpf(a["scope_time"], b["scope_time"], f) if b["scope_time"] > 0.0 else a["scope_time"]
	_pb_cache[id] = d
	return d

# ---------------------------------------------------------------------------------------------
# Events: every signal fires here and on every client
# ---------------------------------------------------------------------------------------------

## What an event changes in this machine's own picture of the match, host and client alike.
func _note_event(sig: String, args: Array) -> void:
	if sig == "kill_logged":
		_on_kill_logged(args[0])
	elif sig == "player_hit":
		# On a client the event may come before the snapshot that says dead, or a stale one after it: the event decides,
		# so a body falls once and the way it was hit (apply_snapshot; `kill_logged`, right behind, has the tick)
		if args[5]:
			_died_at[args[0]] = [_rec_next(), -1]
		if args[5] and not authority and combatants.has(args[0]):
			combatants[args[0]]["alive"] = false
			combatants[args[0]]["dead_tick"] = 1 << 40
		if args[5]:
			reveal_timers.erase(args[0]) # (whoever comes back starts unseen)
		elif args[1] == local_id and args[0] != local_id and combatants.has(local_id):
			var shows := float(LoadoutDB.perk(combatants[local_id]["perks"], "reveal_sec"))
			if shows > 0.0:
				reveal_timers[args[0]] = shows
	elif sig == "shot_fired":
		if not authority and map != null and args[4]["speed"] > 0.0: # (someone still joining has no map to fly it in)
			_launch(args[0], args[1], args[2], (args[3] - args[2]).normalized() * args[4]["speed"])
	elif sig == "bullet_landed":
		var info: Dictionary = args[3]
		if not authority:
			var flying := bullets.find_custom(func(bl: Dictionary) -> bool: return bl["owner"] == args[0] and bl["weapon"] == args[1])
			if flying >= 0:
				bullets.remove_at(flying)
		if info["hit_id"] == "" and info["stop_look"] != "" and WeaponDB.get_spec(args[1]).has("stick_sec"):
			bolt_stuck.emit(args[0], args[2], info["dir"], info["stop_normal"], info["stop_look"])
	elif sig == "phase_changed":
		if args[0] != "round_end":
			_end_outro()
	elif sig == "spawned":
		if args[0] == local_id and playback["active"] and playback["kind"] == "killcam":
			stop_playback()
	elif sig == "spawn_facing":
		combatants[local_id]["yaw"] = args[0]
	elif sig == "fire_updated":
		if args[1].is_empty():
			fires.erase(args[0])
		else:
			fires[args[0]] = {"cells": args[1], "remaining": args[2]}
	elif sig == "medal_earned" or sig == "milestone_reached":
		if args[1] == local_id and profile_path != "" and mode != "freeplay":
			var book: Dictionary = profile["medals" if sig == "medal_earned" else "milestones"]
			book[args[0]] = int(book.get(args[0], 0)) + 1
			if sig == "medal_earned":
				_match_stats["medal"] = int(_match_stats.get("medal", 0)) + 1
	elif sig == "player_joined" or sig == "player_left":
		if authority and lobby_state["status"] != "idle":
			_lobby_people()
	elif sig == "round_started":
		if int(args[0]) > 1:
			_flush_match_kda()
			save_profile()
		_end_outro()
		_medal = {"blood": false, "clutch": {}, "multi": {}}
		reveal_timers.clear()
		fires.clear()
		if not authority:
			scorched.clear()
			birds.clear()
			bullets.clear()
	elif sig == "wind_changed":
		wind = args[0]
	elif sig == "match_started":
		# A new match starts clear and dry, and says so to whoever draws the fog and the water
		for what: String in ["fog", "tide"]:
			if (_fog_on if what == "fog" else _tide_on):
				map_changed.emit(what, false)
		_fog_on = false
		_tide_on = false
		map_state = {"fog": 0.0, "tide": 0.0}
		_life_tricks = 0
		_match_stats = {}
		_match_saved_deaths = 0
		_match_saved_assists = 0
		_map_lines.clear()
	elif sig == "match_ended":
		_profile_match(args[0])
	elif sig == "map_changed":
		if args[0] == "fog":
			_fog_on = args[1]
		else:
			_tide_on = args[1]
	elif sig == "zone_scorched":
		if not scorched.has(args[0]):
			scorched.append(args[0])
	elif sig == "birds_flushed":
		birds[args[0]] = BIRDS_BACK_SEC
	elif sig == "birds_returned":
		birds.erase(args[0])

func _emit(sig: String, args: Array, except_id: String = "") -> void:
	_note_event(sig, args)
	callv("emit_signal", [sig] + args)
	if authority and NetManager.is_hosting:
		NetManager.broadcast_event(sig, args, int(combatants.get(except_id, {}).get("peer", 0)))

## For one player only (their money, their hit marker).
func _emit_to(id: String, sig: String, args: Array) -> void:
	if id == local_id and not dedicated:
		callv("emit_signal", [sig] + args)
	elif authority and NetManager.is_hosting and combatants.has(id) and int(combatants[id]["peer"]) > 1:
		NetManager.send_event(int(combatants[id]["peer"]), sig, args)

## Client: an event from the host.
func receive_event(sig: String, args: Array) -> void:
	if authority or not has_signal(sig):
		return
	if (sig == "shot_fired" or sig == "throw_started" or sig == "heavy_started") and args[0] == local_id:
		return # already drawn when the trigger was pulled
	_note_event(sig, args)
	callv("emit_signal", [sig] + args)

# ---------------------------------------------------------------------------------------------
# Network state: host side
# ---------------------------------------------------------------------------------------------

const ROSTER_KEYS: Array[String] = ["id", "name", "team", "is_bot", "peer", "skin", "finishes", "attachments", "perks", "melee", "skins", "mythic", "money", "kills", "kill_streak", "best_streak", "deaths", "assists",
	"primary_weapon", "secondary_weapon", "has_defuse_kit", "mollies", "flashes", "smokes", "streak_score", "streaks", "has_bomb", "score", "lives", "round_buys"]

## Slow-changing facts about everyone (names, sides, money, loadouts) and the match. Sent when it changes.
func build_roster() -> Dictionary:
	var players: Array = []
	for c: Dictionary in combatants.values():
		var row := {}
		for k in ROSTER_KEYS:
			row[k] = c[k]
		players.append(row)
	return {"players": players, "mode": mode, "map_id": map_id, "config": config, "round": round_number,
		"score": [score_attack, score_defense], "loss": [loss_streak_attack, loss_streak_defense],
		"winner": last_round_winner, "reason": last_round_reason, "match_winner": match_winner,
		"site": attack_target_site, "active": active, "rev": _members_rev, "outro": outro["info"],
		"world": {"wind": wind, "scorched": scorched, "birds": birds, "zone": safe_zone,
			"map": [_fog_on, _tide_on, map_state["fog"], map_state["tide"]]}}

func take_roster_dirty() -> bool:
	var d := _roster_dirty
	_roster_dirty = false
	return d

const PHASES: Array[String] = ["lobby", "buy", "live", "bomb_planted", "round_end", "match_end"]
const BOMB_STATES: Array[String] = ["none", "carried", "dropped", "planted", "defused", "exploded"]

## What changes every tick, packed small (26 bytes a player): everyone's place and pose, the clock, the bomb,
## grenades. Players are in roster order; `_members_rev` says which roster that is.
func build_snapshot() -> Array:
	var buf := StreamPeerBuffer.new()
	for id: String in combatants.keys():
		var c: Dictionary = combatants[id]
		var b: MoveBody = _bodies[id]
		var flags := (1 if c["alive"] else 0) | (2 if c["crouching"] else 0) | (4 if c["ads"] else 0) | (8 if c["reloading"] else 0) \
			| (16 if c["thrusting"] else 0) | (32 if c["mantling"] else 0) | (64 if c["active_slot"] == "melee" else 0) \
			| (128 if c["sprinting"] else 0) | (256 if c["spawn_shield"] > 0.0 else 0) \
			| ((NADE_KEYS.keys().find(c["nade"]) + 1) << 9) \
			| (2048 if c["active_slot"] == "secondary" else 0) \
			| (4096 if c["charge"] > 0.0 else 0) \
			| (RELOAD_STAGES.find(c["reload_stage"]) << 13) # (the throwable in the hand: two bits, 0 = none; the reload: the last three)
		buf.put_16(clampi(roundi(b.px * 100.0), -32768, 32767))
		buf.put_16(clampi(roundi(b.py * 100.0), -32768, 32767))
		buf.put_16(clampi(roundi(b.pz * 100.0), -32768, 32767))
		buf.put_8(clampi(roundi(b.vx * 4.0), -128, 127))
		buf.put_8(clampi(roundi(b.vy * 4.0), -128, 127))
		buf.put_8(clampi(roundi(b.vz * 4.0), -128, 127))
		buf.put_16(roundi(wrapf(c["yaw"], -PI, PI) * 10000.0))
		buf.put_16(roundi(clampf(c["pitch"], -1.6, 1.6) * 10000.0))
		buf.put_u8(b.state)
		buf.put_u16(flags)
		buf.put_u8(roundi(clampf(c["ads_progress"], 0.0, 1.0) * 255.0))
		buf.put_u8(clampi(c["hp"], 0, 255))
		buf.put_u8(mini(255, ceili(clampf(c["planting"], 0.0, 1.0) * 255.0)))
		buf.put_u8(mini(255, ceili(clampf(c["defusing"], 0.0, 1.0) * 255.0)))
		buf.put_u8(clampi(roundi(float(c["overdrive"]) * 10.0), 0, 255))
		buf.put_8(roundi(b.wnx * 127.0))
		buf.put_8(roundi(b.wnz * 127.0))
		buf.put_u8(roundi(clampf(c["glint"], 0.0, 1.0) * 255.0))
		buf.put_u8(mini(int(c["ammo"]), 255)) # whoever watches them sees their rounds and their reload
		buf.put_u8(mini(int(c["reserve"]), 255))
	var gr: Array = []
	for g in grenades:
		gr.append([g["id"], g["type"], g["pos"], g["active"], g["radius"], g["owner"]])
	return [tick, PHASES.find(phase), phase_timer, _members_rev, buf.data_array,
		[BOMB_STATES.find(bomb["status"]), bomb["pos"], bomb["carrier_id"], bomb["site"], bomb["fuse"], bomb["defuse_progress"], bomb["defuser_id"]],
		gr, PackedFloat32Array([intel["attack"]["kite"], intel["attack"]["emp"], intel["defense"]["kite"], intel["defense"]["emp"]]),
		dropped_weapons.map(func(d: Dictionary) -> Array: return [int(d["id"]), str(d["weapon_id"]), str(d["slot"]), d["pos"], float(d["yaw"]), int(d["ammo"]), int(d["reserve"]), str(d["finish"]), str(d["owner_team"])])]

## What only its owner needs, exactly: the body and weapon state to rewind a prediction to.
func build_owner_state(id: String) -> Array:
	if not combatants.has(id):
		return []
	var c: Dictionary = combatants[id]
	var pv: Dictionary = _priv[id]
	return [c["last_seq"], _bodies[id].to_packed(), pv["fire_cd"], pv["reload_timer"], pv["reload_dur"], pv["ads_held"],
		c["ads_progress"], c["ammo"], c["reserve"], c["active_slot"], c["reloading"], c["overdrive"], c["flash_blind"],
		c["mollies"], c["flashes"], c["smokes"], c["respawn_timer"], c["boost"],
		pv["sprint_out"], pv["fire_queued"], c["scope_time"], c["breath"], c["breath_state"],
		c["nade"], c["nade_wind"], pv["nade_fly"], pv["nade_type"], pv["fire_was"], pv["ads_block"], pv["last_item"], _pack_hands(c, pv), float(c.get("thermal", 0.0))]

## The rest of what the hands know, in one whole number (the owner's part of a packet is nearly full): the gun put away,
## its rounds, how long each weapon put away still has to wait, where a round-by-round reload is, a trigger held, and
## whether the button that threw is still down.
func _pack_hands(c: Dictionary, pv: Dictionary) -> int:
	return mini(int(c["stowed"][0]), 255) | mini(int(c["stowed"][1]), 255) << 8 | GUN_SLOTS.find(c["gun_slot"]) << 16 \
		| int(pv["away"]["primary"]) << 17 | int(pv["away"]["secondary"]) << 24 | int(pv["away"]["melee"]) << 31 \
		| RELOAD_STAGES.find(c["reload_stage"]) << 38 | int(pv["charge"]) << 41 | int(pv["fire_block"]) << 47

func _unpack_hands(c: Dictionary, pv: Dictionary, v: int) -> void:
	c["stowed"] = [v & 255, v >> 8 & 255]
	c["gun_slot"] = GUN_SLOTS[v >> 16 & 1]
	pv["away"] = {"primary": v >> 17 & 127, "secondary": v >> 24 & 127, "melee": v >> 31 & 127}
	c["reload_stage"] = RELOAD_STAGES[v >> 38 & 7]
	pv["charge"] = v >> 41 & 63
	pv["fire_block"] = v >> 47 & 1 == 1
	if pv["charge"] == 0:
		c["charge"] = 0.0

# ---------------------------------------------------------------------------------------------
# Network state: client side
# ---------------------------------------------------------------------------------------------

## Client: becomes a viewer of a host's match.
func begin_client(p_local_id: String) -> void:
	stop_match()
	authority = false
	local_id = p_local_id
	_local_seq = 0
	worst_correction = 0.0
	corrections = 0
	teleports = 0

## Back to deciding for itself (left a host's match).
func end_client() -> void:
	stop_match()
	authority = true
	local_id = "p1"

func apply_roster(r: Dictionary) -> void:
	if authority:
		return
	var was_active := active
	mode = r["mode"]
	if map_id != r["map_id"] or map == null:
		map_id = r["map_id"]
		map = MapData.load_map(map_id)
	config = r["config"]
	round_number = r["round"]
	score_attack = r["score"][0]
	score_defense = r["score"][1]
	loss_streak_attack = r["loss"][0]
	loss_streak_defense = r["loss"][1]
	last_round_winner = r["winner"]
	last_round_reason = r["reason"]
	match_winner = r["match_winner"]
	attack_target_site = r["site"]
	outro["info"] = r.get("outro", {})
	var world: Dictionary = r.get("world", {})
	if not world.is_empty():
		if wind != world["wind"]:
			wind = world["wind"]
			wind_changed.emit(wind)
		scorched.assign(world["scorched"])
		birds = world["birds"]
		safe_zone = world.get("zone", safe_zone)
		var ms: Array = world.get("map", [])
		if ms.size() == 4:
			# Someone who joins late gets where the fog and the tide are now, then runs on their own clock
			if absf(float(map_state["fog"]) - float(ms[2])) > 0.1: map_state["fog"] = ms[2]
			if absf(float(map_state["tide"]) - float(ms[3])) > 0.1: map_state["tide"] = ms[3]
			for i in 2:
				if (_fog_on if i == 0 else _tide_on) != ms[i]:
					_note_event("map_changed", ["fog" if i == 0 else "tide", ms[i]])
					map_changed.emit("fog" if i == 0 else "tide", ms[i])
	active = r["active"]
	# Same players in the same order as the host: the per-tick packets rely on it
	var old := combatants
	combatants = {}
	for row: Dictionary in r["players"]:
		var id: String = row["id"]
		if old.has(id):
			combatants[id] = old[id]
		else:
			combatants[id] = _make_combatant(id, row["name"], row["team"], row["is_bot"], row["peer"])
			_bodies[id] = MoveBody.new()
			_priv[id] = _new_priv()
		var c: Dictionary = combatants[id]
		for k: String in row.keys():
			if id == local_id and (k == "mollies" or k == "flashes" or k == "smokes"):
				continue # predicted; the owner state carries the true count
			c[k] = row[k]
		c["weapon"] = best_gun(c)
		c["ready_streak"] = c["streaks"][0] if not c["streaks"].is_empty() else ""
		_priv[id]["specs"].clear()
	for id: String in old.keys():
		if not combatants.has(id):
			_bodies.erase(id)
			_priv.erase(id)
			_prev_pos.erase(id)
	_members_rev = r["rev"]
	if active and not was_active:
		match_started.emit(mode, map_id)
	state_changed.emit()

func apply_snapshot(s: Array, owner_state: Array) -> void:
	if authority or s.size() < 8:
		return
	var srv_tick: int = s[0]
	var now := Time.get_ticks_usec() / 1000000.0 / TICK
	var off := float(srv_tick) - now
	if not _have_offset or absf(off - _tick_offset) > 30.0:
		_tick_offset = off
		_have_offset = true
	else:
		_tick_offset = lerpf(_tick_offset, off, 0.05)
	var passed := srv_tick - tick
	tick = srv_tick
	var new_phase: String = PHASES[clampi(int(s[1]), 0, PHASES.size() - 1)]
	phase_timer = s[2]
	if new_phase != phase:
		phase = new_phase
	_step_outro()
	# Players come in roster order: a packet from before or after a change of roster cannot be read
	if int(s[3]) != _members_rev:
		return
	var buf := StreamPeerBuffer.new()
	buf.data_array = s[4]
	var ids: Array = combatants.keys()
	if buf.get_size() != ids.size() * 26:
		return
	var frame := {"tick": srv_tick, "p": {}}
	for id: String in ids:
		var c: Dictionary = combatants[id]
		var pos := Vector3(buf.get_16(), buf.get_16(), buf.get_16()) * 0.01
		var vel := Vector3(buf.get_8(), buf.get_8(), buf.get_8()) * 0.25
		var syaw := buf.get_16() / 10000.0
		var spitch := buf.get_16() / 10000.0
		var st := clampi(buf.get_u8(), 0, 4)
		var flags := buf.get_u16()
		var ads_p := buf.get_u8() / 255.0
		var was_alive: bool = c["alive"]
		if flags & 1 != 0:
			c["alive"] = srv_tick >= int(c.get("dead_tick", 0)) # not one from before they fell
			c["unheard"] = 0
		elif was_alive:
			# Dead, and how has not arrived yet: the event has half a second before the body falls without it. (Somebody
			# who already lay there when this machine joined is down at once.)
			c["unheard"] = int(c.get("unheard", 15)) + 1
			c["alive"] = c["unheard"] < 15
			if not c["alive"]:
				_died_at[id] = [_rec_next(), -1]
		c["hp"] = buf.get_u8()
		c["planting"] = buf.get_u8() / 255.0
		c["defusing"] = buf.get_u8() / 255.0
		var od := buf.get_u8() / 10.0
		var wn := Vector3(buf.get_8() / 127.0, 0.0, buf.get_8() / 127.0)
		var glint := buf.get_u8() / 255.0
		var ammo := buf.get_u8()
		var reserve := buf.get_u8()
		c["spawn_shield"] = 1.0 if flags & 256 != 0 else 0.0
		frame["p"][id] = [pos, syaw, spitch]
		if id == local_id:
			c["srv_pos"] = pos
			c["srv_yaw"] = syaw
			c["srv_pitch"] = spitch
			if c["alive"] and not was_alive:
				if playback["active"] and playback["kind"] == "killcam":
					stop_playback()
				local_player_respawn_requested.emit()
			continue
		c["pos"] = pos
		c["vel"] = vel
		c["yaw"] = syaw
		c["pitch"] = spitch
		c["move_state"] = MoveBody.STATE_NAMES[st]
		c["crouching"] = flags & 2 != 0
		c["ads"] = flags & 4 != 0
		c["reloading"] = flags & 8 != 0
		c["reload_stage"] = RELOAD_STAGES[mini(flags >> 13, RELOAD_STAGES.size() - 1)]
		c["ammo"] = ammo
		c["reserve"] = reserve
		c["thrusting"] = flags & 16 != 0
		c["mantling"] = flags & 32 != 0
		c["active_slot"] = "melee" if flags & 64 != 0 else GUN_SLOTS[(flags >> 11) & 1]
		# (only that they hold the trigger is sent: how far the coils are follows from how long)
		c["charge"] = minf(1.0, c["charge"] + passed * TICK / float(WeaponDB.WEAPONS["fagulha"]["charged"]["full"])) if flags & 4096 != 0 else 0.0
		c["sprinting"] = flags & 128 != 0
		c["nade"] = ([""] + NADE_KEYS.keys())[(flags >> 9) & 3]
		c["ads_progress"] = ads_p
		c["glint"] = glint
		c["overdrive"] = od
		c["wall_normal"] = wn
	_snap_buf.append(frame)
	if _snap_buf.size() > 40:
		_snap_buf.pop_front()
	var bs: Array = s[5]
	var new_bomb: String = BOMB_STATES[clampi(int(bs[0]), 0, BOMB_STATES.size() - 1)]
	bomb["status"] = new_bomb
	bomb["pos"] = bs[1]
	bomb["carrier_id"] = bs[2]
	bomb["site"] = bs[3]
	bomb["fuse"] = bs[4]
	bomb["defuse_progress"] = bs[5]
	bomb["defuser_id"] = bs[6]
	for id: String in combatants.keys():
		combatants[id]["has_bomb"] = new_bomb == "carried" and bs[2] == id
	grenades.clear()
	for g: Array in s[6]:
		grenades.append({"id": g[0], "type": g[1], "pos": g[2], "active": g[3], "radius": g[4], "owner": g[5], "vel": Vector3.ZERO, "resting": false, "remaining": 0.0, "team": ""})
	var it: PackedFloat32Array = s[7]
	intel["attack"]["kite"] = it[0]
	intel["attack"]["emp"] = it[1]
	intel["defense"]["kite"] = it[2]
	intel["defense"]["emp"] = it[3]
	if s.size() > 8:
		dropped_weapons.clear()
		for d: Array in s[8]:
			dropped_weapons.append({"id": int(d[0]), "weapon_id": str(d[1]), "slot": str(d[2]), "pos": d[3], "yaw": float(d[4]),
				"ammo": int(d[5]), "reserve": int(d[6]), "finish": str(d[7]), "owner_team": str(d[8]), "ttl": PICKUP_FFA_TTL})
	if owner_state.size() >= 18:
		_reconcile(owner_state)

## The host's word on the local player: take it, then play again every input it has not seen yet.
func _reconcile(o: Array) -> void:
	if not combatants.has(local_id):
		return
	var c: Dictionary = combatants[local_id]
	var b: MoveBody = _bodies[local_id]
	var pv: Dictionary = _priv[local_id]
	var before := Vector3(b.px, b.py, b.pz)
	var acked: int = o[0]
	while not _pending.is_empty() and _pending[0].seq <= acked:
		_pending.pop_front()
	b.from_packed(o[1])
	pv["fire_cd"] = o[2]
	pv["reload_timer"] = o[3]
	pv["reload_dur"] = o[4]
	pv["ads_held"] = o[5]
	c["ads_progress"] = o[6]
	c["ammo"] = o[7]
	c["reserve"] = o[8]
	c["active_slot"] = o[9]
	c["reloading"] = o[10]
	c["overdrive"] = o[11]
	c["flash_blind"] = o[12]
	c["mollies"] = o[13]
	c["flashes"] = o[14]
	c["smokes"] = o[15]
	c["respawn_timer"] = o[16]
	if o.size() > 22:
		pv["sprint_out"] = o[18]
		pv["fire_queued"] = o[19]
		c["scope_time"] = o[20]
		c["breath"] = o[21]
		c["breath_state"] = o[22]
	if o.size() > 30:
		_unpack_hands(c, pv, o[30])
		pv["last_item"] = o[29]
		pv["fire_was"] = o[27]
		pv["ads_block"] = o[28]
		c["nade"] = o[23]
		c["nade_wind"] = o[24]
		pv["nade_fly"] = o[25]
		pv["nade_type"] = o[26]
	if o.size() > 31:
		c["thermal"] = float(o[31])
	_sync_public(c, b)
	if c["alive"]:
		_replaying = true
		var frozen := phase == "buy"
		var live := phase == "live" or phase == "bomb_planted"
		for inp in _pending:
			_step_player(local_id, c, b, pv, inp, inp.dt, frozen, live)
			if not frozen and c["alive"]:
				_separate_local(c, b)
		_replaying = false
	var after := Vector3(b.px, b.py, b.pz)
	var err := before.distance_to(after)
	last_correction = err
	if err >= 2.0:
		teleports += 1
	elif err > 0.0005:
		corrections += 1
		worst_correction = maxf(worst_correction, err)
		# Small: ease it out over a few frames. Large (a respawn, a teleport): take it at once.
		_view_offset = (_view_offset + before - after) if err < 2.0 else Vector3.ZERO
	if err >= 2.0:
		_prev_pos[local_id] = after

func _separate_local(c: Dictionary, b: MoveBody) -> void:
	var others: Array = []
	for oid: String in combatants.keys():
		if oid == local_id:
			continue
		var oc: Dictionary = combatants[oid]
		if oc["alive"]:
			var oh := MoveSim.height_for(bool(oc["crouching"]), oc["move_state"] == "sliding")
			others.append([oc["pos"], oh])
	if not others.is_empty():
		MoveSim.separate_one(map, b, others)
		c["pos"] = Vector3(b.px, b.py, b.pz)
		c["vel"] = Vector3(b.vx, b.vy, b.vz)

func _client_tick(dt: float) -> void:
	_age_fires(dt)
	_shrink_zone(dt)
	_step_map(dt)
	_step_bullets(dt)
	_view_offset *= 0.8
	if _view_offset.length_squared() < 1e-8:
		_view_offset = Vector3.ZERO
	var render_tick := Time.get_ticks_usec() / 1000000.0 / TICK + _tick_offset - INTERP_TICKS
	_interpolate_others(render_tick)
	if not combatants.has(local_id):
		return
	var c: Dictionary = combatants[local_id]
	var inp := _take_local_input()
	inp.dt = dt
	inp.view_tick = render_tick
	if c["alive"]:
		var b: MoveBody = _bodies[local_id]
		_prev_pos[local_id] = c["pos"]
		_pending.append(inp)
		if _pending.size() > 120:
			_pending.pop_front()
		_step_player(local_id, c, b, _priv[local_id], inp, dt, phase == "buy", phase == "live" or phase == "bomb_planted")
		if phase != "buy" and c["alive"]:
			_separate_local(c, b)
	c["flash_blind"] = maxf(0.0, c["flash_blind"] - dt * 0.42)
	# The last three inputs every tick: one lost packet costs nothing
	var packed: Array = []
	for i in range(maxi(0, _pending.size() - 3), _pending.size()):
		packed.append(_pending[i].to_array())
	if packed.is_empty():
		packed.append(inp.to_array())
	NetManager.send_inputs(packed)

## Other players are drawn a tenth of a second in the past, between two things the host really said.
func _interpolate_others(render_tick: float) -> void:
	if _snap_buf.size() < 2:
		return
	var a: Dictionary = _snap_buf[0]
	var b: Dictionary = _snap_buf[_snap_buf.size() - 1]
	for i in range(_snap_buf.size() - 1, 0, -1):
		if float(_snap_buf[i - 1]["tick"]) <= render_tick:
			a = _snap_buf[i - 1]
			b = _snap_buf[i]
			break
	var span := float(b["tick"] - a["tick"])
	var f := clampf((render_tick - float(a["tick"])) / span, 0.0, 1.25) if span > 0.0 else 1.0
	for id: String in b["p"].keys():
		if id == local_id or not combatants.has(id):
			continue
		var pb: Array = b["p"][id]
		var pa: Array = a["p"].get(id, pb)
		var c: Dictionary = combatants[id]
		if pa[0].distance_squared_to(pb[0]) > 16.0:
			c["view_pos"] = pb[0]
		else:
			c["view_pos"] = pa[0].lerp(pb[0], f)
		c["view_yaw"] = lerp_angle(pa[1], pb[1], minf(f, 1.0))
		c["view_pitch"] = lerpf(pa[2], pb[2], minf(f, 1.0))

# ---------------------------------------------------------------------------------------------
# Classes: guns, attachments, perks (LoadoutDB). The same sums on the host and on the player's own machine
# ---------------------------------------------------------------------------------------------

## A weapon's numbers in this player's hands: WeaponDB's own, or with what their class makes of them.
func spec_of(id: String, weapon_id: String) -> Dictionary:
	var c: Dictionary = combatants.get(id, {})
	if c.is_empty() or (c["perks"].is_empty() and c["attachments"].is_empty()):
		return WeaponDB.get_spec(weapon_id)
	var made: Dictionary = _priv[id]["specs"]
	if not made.has(weapon_id):
		made[weapon_id] = LoadoutDB.effective_spec(weapon_id, parts_on(c, weapon_id), c["perks"])
	return made[weapon_id]

## The attachments on a weapon a player holds, {mag, laser}: those of the class, on the class's own gun only.
func parts_on(c: Dictionary, weapon_id: String) -> Dictionary:
	for on: Dictionary in c.get("attachments", {}).values():
		if on["weapon"] == weapon_id:
			return {"mag": on["mag"], "laser": on["laser"]}
	return {"mag": "", "laser": ""}

## Takes one of the five classes for a player: number `class_idx`, or `class_data` in its place. This machine's player is
## held to what the profile has opened, and the class is kept there; a guest's comes from their own machine, so only what
## exists counts. It is put on at once while nobody can fight, else with the next life or round.
## Returns the class as it was taken, {} if there is none.
func select_class(id: String, class_idx: int, class_data: Dictionary = {}) -> Dictionary:
	var cls := {}
	if id == local_id and not dedicated:
		var classes := LoadoutDB.ensure_classes(profile)
		if class_idx < 0 or class_idx >= classes.size():
			return {}
		cls = LoadoutDB.sanitize_class(classes[class_idx] if class_data.is_empty() else class_data, profile)
		(classes[class_idx] as Dictionary).merge(cls, true)
		profile["active_class"] = class_idx
		save_profile()
		if not authority:
			NetManager.send_class(class_idx, cls)
	elif not class_data.is_empty():
		cls = LoadoutDB.sanitize_class(class_data, {}, false)
	if not authority or cls.is_empty() or not combatants.has(id):
		return cls
	_take_class(id, cls.duplicate(true))
	var c: Dictionary = combatants[id]
	if not active or (c["alive"] and (phase == "buy" or mode == "freeplay")):
		_wear_class(c)
		if active:
			if mode == "ffa":
				_strip(c)
			_hands_off(c, _priv[id])
			c["ads_progress"] = 0.0
			_fill_guns(c)
			state_changed.emit()
	return cls

func _take_class(id: String, cls: Dictionary) -> void:
	var pv: Dictionary = _priv[id]
	pv["loadout_class"] = cls
	pv["class_due"] = true
	# Free for all hands out the class's own guns; one that names no primary gets the Kairos
	pv["ffa_weapon"] = cls["primary"] if WeaponDB.WEAPONS.get(cls["primary"], {}).get("slot", "") == "primary" else WeaponDB.FFA_WEAPON
	pv["ffa_secondary"] = cls["secondary"]

## Puts the chosen class on, once (host). In Search and Destroy its guns still have to be bought.
func _wear_class(c: Dictionary) -> void:
	var pv: Dictionary = _priv[c["id"]]
	var cls: Dictionary = pv["loadout_class"]
	if cls.is_empty() or not pv["class_due"]:
		return
	pv["class_due"] = false
	pv["specs"] = {}
	c["perks"] = [cls["perk1"], cls["perk2"]].filter(func(p: String) -> bool: return p != "")
	c["melee"] = cls["melee"]
	c["attachments"] = {}
	for slot: String in GUN_SLOTS:
		var on: Dictionary = cls["attachments"][slot]
		if on["mag"] != "" or on["laser"] != "":
			c["attachments"][slot] = {"weapon": cls[slot], "mag": on["mag"], "laser": on["laser"]}
	if mode == "freeplay":
		c["primary_weapon"] = cls["primary"]
		c["secondary_weapon"] = cls["secondary"]
	_roster_dirty = true

## Scavenger: a kill heals and brings a magazine, into the gun first and the rest to the others. (One in the Chamber
## gives its one bullet a kill and no more.)
func _scavenge(c: Dictionary) -> void:
	c["hp"] = mini(100, int(c["hp"]) + int(LoadoutDB.perk(c["perks"], "heal_on_kill")))
	if mode == "oitc" or not LoadoutDB.perk(c["perks"], "refill_mag_on_kill"):
		return
	var spec := spec_of(c["id"], c[c["gun_slot"] + "_weapon"])
	var brings := int(spec["mag_size"])
	var room := brings - int(c["ammo"]) if not c["reloading"] else 0 # (hands that are at it already put it in the pocket)
	c["ammo"] += room
	c["reserve"] = maxi(int(c["reserve"]), mini(int(spec["reserve_max"]), int(c["reserve"]) + brings - room))

# ---------------------------------------------------------------------------------------------
# The lobby before a match: who is in, the vote for the map, the seconds to go. The host keeps it, guests see it
# ---------------------------------------------------------------------------------------------

const LOBBY_AUTO_SEC := 40.0 # from the first one in, or the end of a match, to the next match
const LOBBY_FAST_SEC := 3.0 # what is left of them when the leader has waited enough

## status: "idle" (none is open), "waiting" (nobody is in it), "countdown", "in_match" (it opens again after the match, on
## the next map of `rotation`). votes: {player id: map id}. players: [{id, name, level, operator, ready, host}]; `ready` is
## always true, a lobby waits for nobody.
var lobby_state: Dictionary = {"status": "idle", "mode": "ffa", "map_id": "ribeira", "rotation": maps_for_mode("ffa"),
	"votes": {}, "countdown": 0.0, "players": []}
var _lobby_asked := "" # the map enter_lobby was last called with

func _lobby_open() -> bool:
	return lobby_state["status"] == "waiting" or lobby_state["status"] == "countdown"

## Opens the lobby (host or offline), out of a running match too: everybody stays, the bots go. "" = the mode and the map
## it had. One that is open keeps its people, votes and countdown and only takes the mode and the map, and the map only
## if it is another than the last time: the menu asks each time its page opens, and the rotation may have moved on.
func enter_lobby(p_mode: String = "", p_map_id: String = "") -> void:
	if not authority:
		return
	if _lobby_open():
		set_lobby_config(p_mode, p_map_id if p_map_id != _lobby_asked else "")
	else:
		_open_lobby(p_mode, p_map_id)
	_lobby_asked = p_map_id

func _open_lobby(p_mode: String, p_map_id: String) -> void:
	if active:
		save_profile()
	active = false
	phase = "lobby"
	round_number = 0
	stop_playback()
	_end_outro()
	bullets.clear()
	grenades.clear()
	dropped_weapons.clear()
	_round_last_kill = {}
	fires.clear()
	kill_feed.clear()
	for id: String in combatants.keys():
		if combatants[id]["is_bot"]:
			_erase(id)
	if not dedicated:
		if not combatants.has(local_id):
			add_human(local_id, GameConfig.player_name, 1)
		set_look(local_id, GameConfig.look())
	var m: String = p_mode if MODES.has(p_mode) else str(lobby_state["mode"])
	var rot: Array = MatchManager.maps_for_mode(m)
	var chosen_map: String = p_map_id if p_map_id in rot else (str(lobby_state["map_id"]) if str(lobby_state["map_id"]) in rot else rot[0])
	lobby_state.merge({"status": "waiting", "mode": m, "map_id": chosen_map, "rotation": rot, "votes": {}, "countdown": 0.0}, true)
	_roster_dirty = true
	_lobby_people()
	_emit("phase_changed", [phase])
	state_changed.emit()

## Nothing waits for it any more. It is still understood, for a game that says it.
func set_lobby_ready(_id: String, _ready: bool) -> void:
	pass

## A vote for a map of the rotation; "" takes it back.
func vote_lobby_map(id: String, p_map_id: String) -> void:
	if not authority or not _lobby_open() or not combatants.has(id) or not (p_map_id == "" or p_map_id in lobby_state["rotation"]):
		return
	if p_map_id == "":
		lobby_state["votes"].erase(id)
	else:
		lobby_state["votes"][id] = p_map_id
	_tell_lobby()

## Until the last seconds.
func set_lobby_config(p_mode: String, p_map_id: String) -> void:
	if not authority or not _lobby_open() or (lobby_state["status"] == "countdown" and float(lobby_state["countdown"]) <= LOBBY_FAST_SEC):
		return
	if MODES.has(p_mode):
		lobby_state["mode"] = p_mode
	lobby_state["rotation"] = MatchManager.maps_for_mode(str(lobby_state["mode"]))
	if p_map_id in lobby_state["rotation"]:
		lobby_state["map_id"] = p_map_id
	elif not (lobby_state["map_id"] in lobby_state["rotation"]):
		lobby_state["map_id"] = lobby_state["rotation"][0]
	for vid: String in lobby_state["votes"].keys():
		if not (lobby_state["votes"][vid] in lobby_state["rotation"]):
			lobby_state["votes"].erase(vid)
	_tell_lobby()

## It counts by itself; this shortens the wait, and never makes it longer.
func start_lobby_countdown(seconds: float = LOBBY_FAST_SEC) -> void:
	if authority and _lobby_open():
		_count_down(minf(float(lobby_state["countdown"]), seconds) if lobby_state["status"] == "countdown" else seconds)

func _count_down(seconds: float) -> void:
	lobby_state["status"] = "countdown"
	lobby_state["countdown"] = maxf(0.0, seconds)
	_tell_lobby()

## Somebody came or went: the seconds run while there is anybody to play.
func _lobby_people() -> void:
	var people := human_count()
	if people > 0 and lobby_state["status"] == "waiting":
		_count_down(LOBBY_AUTO_SEC)
		return
	if people == 0 and _lobby_open():
		lobby_state.merge({"status": "waiting", "countdown": 0.0}, true)
	_tell_lobby()

func _step_lobby(dt: float) -> void:
	if lobby_state["status"] != "countdown":
		return
	var second := ceili(float(lobby_state["countdown"]))
	lobby_state["countdown"] = maxf(0.0, float(lobby_state["countdown"]) - dt)
	if not authority:
		return # (a guest's runs along; the host's word starts the match)
	if lobby_state["countdown"] <= 0.0:
		start_match(lobby_state["mode"], lobby_map())
	elif ceili(float(lobby_state["countdown"])) != second:
		_tell_lobby()

## The map the lobby would play now: the one with the most votes. A draw goes to the one that is set, if it is in it.
func lobby_map() -> String:
	var count := {}
	for m: String in lobby_state["votes"].values():
		count[m] = int(count.get(m, 0)) + 1
	var best: String = lobby_state["map_id"]
	for m: String in count:
		if count[m] > int(count.get(best, 0)):
			best = m
	return best

## The map after the one played last.
func next_rotation_map() -> String:
	var all: Array = MatchManager.maps_for_mode(mode)
	return all[(all.find(map_id) + 1) % all.size()]

## Who may start it and set mode and map: the host, or the first player in on a server.
func _lobby_leader() -> String:
	if not dedicated:
		return local_id
	for id: String in combatants:
		if not combatants[id]["is_bot"]:
			return id
	return ""

## Host: what a guest asks for (NetManager.send_lobby_...), and this machine's own player by the same way.
func receive_lobby_action(id: String, action: String, args: Array) -> void:
	var kinds: Array = args.map(func(a: Variant) -> int: return typeof(a))
	if action == "ready" and kinds == [TYPE_BOOL]:
		set_lobby_ready(id, args[0])
	elif action == "vote" and kinds == [TYPE_STRING]:
		vote_lobby_map(id, args[0])
	elif action == "switch_team" and kinds.is_empty():
		switch_team(id)
	elif id != _lobby_leader():
		return
	elif action == "config" and kinds == [TYPE_STRING, TYPE_STRING]:
		set_lobby_config(args[0], args[1])
	elif action == "start" and kinds.is_empty():
		start_lobby_countdown()

## Guest: the lobby as the host has it.
func receive_lobby(state: Dictionary) -> void:
	if authority:
		return
	lobby_state = state
	if _lobby_open() and active: # the match is over and everybody waits for the next one
		active = false
		phase = "lobby"
		stop_playback()
	lobby_changed.emit(lobby_state)

func _tell_lobby() -> void:
	lobby_state["players"] = []
	for c: Dictionary in combatants.values():
		if not c["is_bot"]:
			var pv: Dictionary = _priv[c["id"]]
			lobby_state["players"].append({"id": c["id"], "name": c["name"], "level": pv["level"], "operator": pv["operators"].get("attack", ""),
				"team": str(c.get("team", "attack")), "ready": true, "host": c["id"] == _lobby_leader()})
	for id: String in lobby_state["votes"].keys():
		if not combatants.has(id):
			lobby_state["votes"].erase(id)
	lobby_changed.emit(lobby_state)
	NetManager.tell_lobby(lobby_state)

func _close_lobby() -> void:
	if lobby_state["status"] != "idle":
		lobby_state.merge({"status": "idle", "votes": {}, "countdown": 0.0, "players": []}, true)
		lobby_changed.emit(lobby_state)

# ---------------------------------------------------------------------------------------------
# Safe team switching (S&D) and All / Team text chat
# ---------------------------------------------------------------------------------------------

func request_switch_team() -> void:
	if NetManager.is_connected_client:
		NetManager.send_switch_team()
	else:
		switch_team(local_id)

func switch_team(id: String) -> Dictionary:
	if not authority:
		return {"ok": false, "msg": "Host only"}
	var c: Dictionary = combatants.get(id, {})
	if c.is_empty() or c["is_bot"]:
		return {"ok": false, "msg": "Unknown player"}
	var in_lobby := _lobby_open() and str(lobby_state.get("mode", "")) == "snd"
	var in_match := active and mode == "snd" and phase in ["buy", "live", "bomb_planted", "round_end"]
	if not in_lobby and not in_match:
		return {"ok": false, "msg": "Team switch only in S&D"}
	var cur := str(c["team"])
	if cur not in ["attack", "defense"]:
		cur = "attack"
	var target := "defense" if cur == "attack" else "attack"
	var cap: int = int(config["max_per_team"])
	var cur_h := 0
	var tgt_h := 0
	for other: Dictionary in combatants.values():
		if not other["is_bot"]:
			if other["team"] == cur:
				cur_h += 1
			elif other["team"] == target:
				tgt_h += 1
	var total_h := cur_h + tgt_h
	if tgt_h >= cap:
		return {"ok": false, "msg": "Team is full"}
	if total_h >= 6 and tgt_h > cur_h:
		return {"ok": false, "msg": "Teams must stay balanced"}
	var pv: Dictionary = _priv[id]
	if in_match and int(pv.get("switched_round", -1)) == round_number:
		return {"ok": false, "msg": "Already switched this round"}
	if in_match:
		pv["switched_round"] = round_number
		if c["has_bomb"]:
			c["has_bomb"] = false
			bomb["status"] = "dropped"
			bomb["carrier_id"] = ""
			bomb["pos"] = c["pos"]
			_emit("bomb_state_changed", [bomb["status"], bomb["pos"], "", 0.0])
	c["team"] = target
	lobby_teams[id] = target
	if in_lobby:
		_roster_dirty = true
		_tell_lobby()
		state_changed.emit()
		return {"ok": true, "msg": "Switched team"}
	# Keep both sides at 5v5 by swapping a bot back if the target side overflows
	if team_ids(target).size() > cap:
		for bid: String in team_ids(target):
			var bot: Dictionary = combatants[bid]
			if bot["is_bot"]:
				if bot["has_bomb"]:
					bot["has_bomb"] = false
					bomb["status"] = "dropped"
					bomb["carrier_id"] = ""
					bomb["pos"] = bot["pos"]
					_emit("bomb_state_changed", [bomb["status"], bomb["pos"], "", 0.0])
				bot["team"] = cur
				if phase == "buy":
					_prepare_for_round(bot, maxi(0, team_ids(cur).size() - 1))
				break
	if phase == "buy":
		c["skin"] = str(pv["operators"].get(target, c["skin"]))
		_prepare_for_round(c, maxi(0, team_ids(target).size() - 1))
	else:
		c["alive"] = false
		c["respawn_timer"] = 0.0
	_roster_dirty = true
	_emit("announcement", ["", "%s switched sides" % c["name"], ""])
	state_changed.emit()
	return {"ok": true, "msg": "Switched team"}

static func sanitize_chat(raw: String) -> String:
	var out := ""
	for i in raw.length():
		var code := raw.unicode_at(i)
		if code >= 32 and code != 127:
			out += raw[i]
	return out.strip_edges().left(140)

func send_chat(scope: String, raw_text: String) -> void:
	var eff := "team" if scope == "team" else "all"
	var clean := sanitize_chat(raw_text)
	if clean == "":
		return
	if NetManager.is_connected_client:
		NetManager.send_chat(eff, clean)
	else:
		receive_chat_from(local_id, eff, clean)

func receive_chat_from(id: String, scope: String, raw_text: String) -> void:
	if not authority:
		return
	var clean := sanitize_chat(raw_text)
	if clean == "":
		return
	var c: Dictionary = combatants.get(id, {})
	var sname := str(c.get("name", GameConfig.player_name if id == local_id else "Player"))
	var team := str(c.get("team", ""))
	var team_mode := (active and not is_ffa() and mode != "freeplay") or (_lobby_open() and str(lobby_state.get("mode", "")) == "snd")
	var eff_scope := "team" if (scope == "team" and team_mode and team in ["attack", "defense"]) else "all"
	var my_team := str(combatants.get(local_id, {}).get("team", ""))
	if not dedicated and (eff_scope == "all" or my_team == team):
		receive_chat_client(id, sname, team, eff_scope, clean)
	if NetManager.is_hosting:
		if eff_scope == "all":
			NetManager.broadcast_chat(id, sname, team, eff_scope, clean)
		else:
			for peer: int in NetManager.connected_peers.keys():
				if peer == 1:
					continue
				if str(combatants.get("p%d" % peer, {}).get("team", "")) == team:
					NetManager.send_chat_to(peer, id, sname, team, eff_scope, clean)

func receive_chat_client(sender_id: String, sender_name: String, team: String, scope: String, text: String) -> void:
	var clean := sanitize_chat(text)
	if clean == "":
		return
	chat_log.append({"id": sender_id, "name": sender_name, "team": team, "scope": scope, "text": clean, "at": Time.get_ticks_msec()})
	while chat_log.size() > 40:
		chat_log.pop_front()
	chat_received.emit(sender_id, sender_name, team, scope, clean)
