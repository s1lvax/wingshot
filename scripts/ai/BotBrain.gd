class_name BotBrain
extends RefCounted
## What a bot decides each tick: where to go, where to look, when to shoot. It returns the same keys a player
## presses (MoveInput), so a bot moves and shoots through exactly the same rules as a person.
## Ported from the browser game's botAI.ts, then taught the map: routes, holds with their look points,
## post-plant spots, plant spots, lurks and ledges from the map file.

## Per shot at a standing player the old game measured: easy 6 in 10 at 10 m, medium 5 in 10 at 20 m,
## hard 9 in 10 at 20 m. Same numbers here.
## How good a bot is. Tuned so "easy" loses to someone new to the game and "medium" is a fair fight; "elite" is
## what "hard" used to be.
##   reaction     seconds from seeing an enemy to starting to aim at them (each fight rolls 0.8 to 1.25 times this)
##   aim_speed    how fast the crosshair closes on its aim point (1/s)
##   turn         the fastest the view can turn, radians a second: nobody snaps round
##   tracking     share of a moving target's drift across the view that is followed
##   aim_error    radians of error on a shot at a standing target nearby (0.05 is 1 m at 20 m)
##   move_miss    extra error, as a share, on a target moving at a sprint; dist_miss the same per 40 m of distance
##   overshoot    share of the swing onto a new target that carries past it before settling back
##   scope_hold   seconds the scope must be up before the shot: no instant quickscopes
##   shot_delay   seconds added between shots
##   fov          half-angle of what is noticed without being heard; headshot: share of shots aimed at the head
##   sense        share of the game's ideas it has in any one life (a smoke across a sightline, a flash before a swing, a step
##                back behind the corner while the bolt works ...): see _knows()
const SKILL := {
	"easy": {"reaction": 0.7, "aim_speed": 3.0, "turn": 3.2, "tracking": 0.3, "aim_error": 0.085, "move_miss": 2.0, "dist_miss": 0.8,
		"overshoot": 0.45, "scope_hold": 0.55, "shot_delay": 0.6, "fov": 0.8, "headshot": 0.02, "sense": 0.12},
	"medium": {"reaction": 0.35, "aim_speed": 4.8, "turn": 5.0, "tracking": 0.5, "aim_error": 0.06, "move_miss": 1.1, "dist_miss": 0.6,
		"overshoot": 0.3, "scope_hold": 0.32, "shot_delay": 0.25, "fov": 1.0, "headshot": 0.06, "sense": 0.45},
	"hard": {"reaction": 0.27, "aim_speed": 6.5, "turn": 6.5, "tracking": 0.72, "aim_error": 0.04, "move_miss": 1.0, "dist_miss": 0.4,
		"overshoot": 0.18, "scope_hold": 0.2, "shot_delay": 0.1, "fov": 1.15, "headshot": 0.12, "lead": 0.6, "sense": 0.8},
	"elite": {"reaction": 0.2, "aim_speed": 9.0, "turn": 9.0, "tracking": 0.9, "aim_error": 0.022, "move_miss": 0.3, "dist_miss": 0.2,
		"overshoot": 0.08, "scope_hold": 0.08, "shot_delay": 0.0, "fov": 1.4, "headshot": 0.25, "lead": 0.95, "sense": 1.0},
}
## Footsteps: enemies this close are noticed whichever way the bot faces.
const EARSHOT_M := 8.0
## A gunshot is heard from this far.
const GUNSHOT_M := 40.0
## A bot that cannot settle on a moving target takes the shot anyway after this long, if it is close.
const PATIENCE_SEC := 1.0
const SCAN_EVERY := 0.15
## With the rifle's magazine empty and an enemy this near, the sidearm.
const POCKET_M := 25.0
## How often one that can afford a better rifle takes a precision gun instead, and one with money for a Pilum only a
## better sidearm.
const PRECISION_SHARE := 0.35
## Nearer than this a rail pistol is tapped, beyond it charged; and a half-filled tube is good enough to shoot from the hip.
const RAIL_FROM_M := 14.0
const HIP_M := 12.0
## The guns that are at their best up close, and how close: 870 Slug, 1894 Ranger, TAC-15, DB-45, XM-9 RAIL, R-357. Everything else
## is a rifle with a scope: it takes the long looks and keeps its distance.
const REACH := {"brecha": 10.0, "acor": 13.0, "virote": 22.0, "estalo": 10.0, "fagulha": 18.0, "shrike": 16.0}
## A gun that takes at least this long to its next shot is made ready behind a corner; a quicker one keeps its sights up.
const DUCK_SEC := 0.8
## A defuse is heard from this far.
const DEFUSE_EAR_M := 45.0
## The bomb hurts to 17 m.
const BLAST_M := 18.5
## Inside a cloud somebody this near is a shape all the same: a defuse behind smoke is answered by walking in.
const SMOKE_REACH_M := 2.5

# What a side knows together: the last enemy anyone on it saw. team -> {"pos", "tick", "bomb"}
static var calls: Dictionary = {}
static var atk_site: String = "A"
static var atk_rotated: bool = false
static var atk_count: int = 0

## The round's plan, one for each side, chosen in plan_round(). A side leans away from the plan it just lost with
## and toward the site that has been falling; what was played is kept in `history` (one entry a round).
##   attack: rush_a, rush_b (straight in), split (staged outside from different ways in, hit together),
##           late (slow default: spread out, wait, hit late), fake (two show at the other site, then everyone hits)
##   defence: hold (two, one, two), stack_a, stack_b (four on one site), retake (light sites, heavy middle),
##            push (two go out down one of the ways in for the first part of the round)
const ATK_PLANS: Array[String] = ["rush_a", "rush_b", "split", "late", "fake"]
const DEF_PLANS: Array[String] = ["hold", "stack_a", "stack_b", "retake", "push"]
static var atk_plan: String = "late"
static var def_plan: String = "hold"
static var plan_w: Dictionary = {}                    # plan -> weight (1 to start, and back toward 1 every round)
static var plan_used: Dictionary = {}                 # plan -> the round it was last played
static var site_w: Dictionary = {"A": 1.0, "B": 1.0}  # how well hitting each site has gone
static var site_hits: Dictionary = {"A": 0, "B": 0}   # where the attack has been going
static var last_lost: Dictionary = {"attack": "", "defense": ""}
static var history: Array[Dictionary] = []
static var _seen := {"round": -1, "attack": 0, "defense": 0, "half": false}

# What the round has come to; plan_round() empties it
static var posts: Array = []            # where the bomb can be watched from: _find_posts()
static var posts_at := Vector3.INF      # the bomb they were worked out for
static var taken := {"attack": {}, "defense": {}}   # side -> {number of a post: who has it}
static var cue := {"id": "", "tick": 0, "fakes": 0}  # the defuse being heard: whose, since when, and how many were broken off
static var dealt: Dictionary = {}       # the sides whose places have been dealt out by weapon this round: _settle()
static var _fitted: Dictionary = {}     # spot of the map file -> how a body can really use it: _fit()

var role: String
var index: int
var rng := RandomNumberGenerator.new()

# The round's plan
var slot: int = 0
var route: Array = []
var lurk: Dictionary = {}
var lurk_until: float = 0.0
var ledge: Dictionary = {}
var job: String = ""              # attack: entry, util, lurk, long or nothing special
var route_i: int = 0              # which of the ways in
var stage_i: int = 0              # which point of the route it waits at
var stage := Vector3.INF          # where to wait before the hit, and until when (phase_timer counts down)
var go_t: float = INF
var fake_site: String = ""        # shows up here first, until go_t
var def_key: String = ""          # defence: the place to hold this round when it is not the usual one
var push := Vector3.INF           # defence: out to here while phase_timer is above push_until
var push_until: float = INF
var team_order: String = ""       # human call: go_a, go_b, mid, follow, hold
var order_by: String = ""
var order_anchor := Vector3.INF

# Ideas (each is had or not had once a life: _knows)
var wits: Dictionary = {}
var trade_at := Vector3.INF       # a team-mate has just fallen to somebody here
var trade_t: float = 0.0
var duck := Vector3.INF           # out of the enemy's sight between shots, then back to duck_from
var duck_from := Vector3.INF
var duck_t: float = 0.0
var duck_cd: float = 0.0
var swing_t: float = 0.0          # the flash is on its way in: go when it has gone off
var cross := Vector3.INF          # a smoke here shuts the sightline the way ahead crosses at cross_at
var cross_at := Vector3.INF
var cross_for := Vector3.INF      # the way it was looked up for
var tap_t: float = 0.0            # a defuse meant to be heard, and then broken off
var tapped: bool = false
var peek_cd: float = 0.0

# Getting there
var path := PackedInt32Array()
var path_i: int = 0
var nav_goal := Vector3.INF
var stuck_ref := Vector3.ZERO     # where it was a second ago, and what it was walking to
var stuck_to := Vector3.INF
var stuck_t: float = 1.0
var stuck_n: int = 0
var unstick_t: float = 0.0
var unstick_side: float = 1.0
var jump_was: bool = false
var boosting_climb: bool = false
var climb_boost_t: float = 0.0
var evade_cd: float = 0.0
var combat_exo: String = ""
var combat_exo_t: float = 0.0
var trick: String = ""
var trick_t: float = 0.0
var trick_side: float = 0.0
var trick_cd: float = 2.0
var crowd_right: float = 0.0

# The fight
var scan_t: float = 0.0
var enemy_id: String = ""
var enemy_dist: float = 0.0
var strafe_dir: float = 1.0
var strafe_t: float = 1.0
var shot_t: float = 0.0
var reaction_t: float = 0.0
var aim_yaw: float = 0.0
var aim_pitch: float = 0.0
var aim_head: bool = false
var over_yaw: float = 0.0    # what is left of the swing past a new target
var over_pitch: float = 0.0
var scope_t: float = 0.0     # how long the sights have been up
var has_last_dir: bool = false
var last_dir_yaw: float = 0.0
var last_dir_pitch: float = 0.0
var last_hp: int = 100
var alert: float = 0.0
var last_enemy_id: String = ""
var last_known := Vector3.INF
var last_known_t: float = 0.0
var heard := Vector3.INF
var heard_t: float = 0.0
var calm_t: float = 0.0
var nade_type: String = ""
var nade_target := Vector3.ZERO
var nade_eyes := Vector3.ZERO # a flash: whom it is for. It has to go off where they can see it
var nade_t: float = 0.0
var nade_pitch: float = INF  # how high to throw it, worked out when the arm goes up
var nade_arc: int = 0        # arcs tried so far, of ARCS
var nade_miss: float = 0.0   # how far off the best one ends
var nade_gone: bool = false  # the key is pressed, the arm is going
var nade_cd: float = 0.0     # seconds until the next one
var nade_no := Vector3.INF   # no arc reaches this one from where it was last tried
var fire_exit := Vector3.INF
var roam := Vector3.INF
static var lead_override := -1.0 # tests: the lead every bot uses, whatever its level
var zone_run: bool = false
var roam_t: float = 0.0
var scan_yaw: float = 0.0
var scan_yaw_t: float = 0.0

# What _decide() wants this tick
var g_pos := Vector3.INF
var g_via: Array = []
var g_look := Vector3.INF
var g_crouch: bool = false
var g_interact: bool = false
var g_quiet: bool = false
var g_face := Vector3.INF         # look here on the way, not where the feet go

func _init(p_role: String, p_index: int) -> void:
	role = p_role
	index = p_index
	rng.seed = randi() # (from the shared one, so that a seeded match is the same match every time)
	strafe_dir = -1.0 if rng.randf() < 0.5 else 1.0
	scan_t = rng.randf() * SCAN_EVERY

func on_spawn() -> void:
	path = PackedInt32Array()
	path_i = 0
	nav_goal = Vector3.INF
	stuck_n = 0
	stuck_t = 1.0
	unstick_t = 0.0
	jump_was = false
	boosting_climb = false
	climb_boost_t = 0.0
	evade_cd = 0.0
	combat_exo = ""
	combat_exo_t = 0.0
	team_order = ""
	order_by = ""
	order_anchor = Vector3.INF
	trick = ""
	trick_cd = 1.0 + rng.randf() * 2.0
	enemy_id = ""
	last_enemy_id = ""
	last_known = Vector3.INF
	heard = Vector3.INF
	heard_t = 0.0
	has_last_dir = false
	last_hp = 100
	alert = 0.0
	shot_t = 0.0
	nade_type = ""
	nade_cd = 0.0
	nade_no = Vector3.INF
	roam = Vector3.INF
	wits.clear()
	trade_t = 0.0
	duck = Vector3.INF
	duck_cd = 0.0
	swing_t = 0.0
	cross = Vector3.INF
	cross_for = Vector3.INF
	tap_t = 0.0
	tapped = false
	peek_cd = 0.0

static func _v(d: Variant) -> Vector3:
	return MapData._v(d)

## Does it think of this? Rolled once a life for each idea, by the level's "sense": an easy bot has few of them, an elite one all.
## To wait for them, to step out of sight between shots and to sidestep through all of a fight is for rounds, where staying alive
## counts: in a free for all it only costs kills (measured: 46 of 100 against bots without it).
func _knows(mm: Node, idea: String) -> bool:
	if idea in ["patience", "duck", "strafe"] and mm.mode != "snd":
		return false
	if not wits.has(idea):
		wits[idea] = rng.randf() < float(SKILL.get(mm.config["bot_difficulty"], SKILL["easy"])["sense"])
	return wits[idea]

## A spot of the map file as a body can use it today: beside whatever has been put on it since, and standing up where a
## crouched pair of eyes sees only its own cover. "view" is how far it looks.
static func _fit(map: MapData, s: Dictionary) -> Dictionary:
	var key := "%d %s" % [map.get_instance_id(), s["pos"]]
	if _fitted.has(key):
		return _fitted[key]
	var at := _v(s["pos"])
	var want := at
	var fits := MoveSim.fits(map, at)
	for i in 32:
		if fits:
			break
		var a := TAU * float(i % 8) / 8.0
		var p := want + Vector3(cos(a), 0.0, sin(a)) * (0.6 + 0.5 * float(i / 8))
		p.y = map.floor_below(p + Vector3(0, 0.5, 0))
		if absf(p.y - want.y) < 0.6 and MoveSim.fits(map, p):
			at = p
			fits = true
	var out := {"pos": at, "look": Vector3.INF, "crouch": bool(s.get("crouch", false)), "view": 0.0}
	if s.has("look"):
		out["look"] = _v(s["look"])
		var low := _view(map, at, out["look"], MoveSim.CROUCH_EYE_HEIGHT)
		var high := _view(map, at, out["look"], MoveSim.EYE_HEIGHT)
		if low < minf(8.0, high):
			out["crouch"] = false
		out["view"] = low if out["crouch"] else high
	_fitted[key] = out
	return out

## How far a pair of eyes `h` over `at` sees towards `look`.
static func _view(map: MapData, at: Vector3, look: Vector3, h: float) -> float:
	var eye := at + Vector3(0, h, 0)
	return map.hit_dist if map.raycast(eye, (look + Vector3(0, 1.2, 0) - eye).normalized(), 80.0) else 80.0

static func _wp(mm: Node, id: Variant) -> Vector3:
	var i: int = mm.map.wp_index(str(id))
	return mm.map.wp_pos[i] if i >= 0 else Vector3.INF

## How likely a plan is by how many rounds ago it was played: hardly ever twice running, and one left alone comes up.
const PLAN_REST: Array[float] = [0.0, 0.1, 0.35, 0.7, 1.0, 1.5]

## One of `plans` by weight. Never the plan this side lost with last round.
static func _pick(plans: Array[String], side: String, now: int) -> String:
	var total := 0.0
	var w: Array[float] = []
	for p in plans:
		var x: float = plan_w.get(p, 1.0)
		x *= 0.0 if p == last_lost[side] else PLAN_REST[clampi(now - int(plan_used.get(p, now - 5)), 0, 5)]
		w.append(x)
		total += x
	var r := randf() * total
	for i in plans.size():
		r -= w[i]
		if r <= 0.0 and w[i] > 0.0:
			plan_used[plans[i]] = now
			return plans[i]
	return plans[randi() % plans.size()]

## What last round taught: the loser's plan is tried less, the winner's more, and a site that fell draws the next hit.
static func _learn(mm: Node) -> void:
	if mm.round_number <= 1 or int(_seen["round"]) != mm.round_number - 1:
		plan_w = {}
		plan_used = {}
		site_w = {"A": 1.0, "B": 1.0}
		site_hits = {"A": 0, "B": 0}
		last_lost = {"attack": "", "defense": ""}
		history = []
	else:
		var da: int = mm.score_attack - int(_seen["attack"])
		var dd: int = mm.score_defense - int(_seen["defense"])
		for p: String in plan_w:
			plan_w[p] = lerpf(plan_w[p], 1.0, 0.15)   # a lesson fades, or a side ends up with two plans left
		last_lost = {"attack": "", "defense": ""}
		if mm._halftime_swapped == _seen["half"] and da + dd == 1:   # after the swap the scores have changed places
			var won := "attack" if da == 1 else "defense"
			var win_plan := atk_plan if won == "attack" else def_plan
			var lose_plan := def_plan if won == "attack" else atk_plan
			plan_w[win_plan] = minf(1.6, float(plan_w.get(win_plan, 1.0)) * 1.2)
			plan_w[lose_plan] = maxf(0.5, float(plan_w.get(lose_plan, 1.0)) * 0.65)
			last_lost = {"attack": atk_plan if won == "defense" else "", "defense": def_plan if won == "attack" else ""}
			site_w[atk_site] = clampf(float(site_w.get(atk_site, 1.0)) * (1.35 if won == "attack" else 0.7), 0.3, 3.0)
			site_hits[atk_site] = int(site_hits.get(atk_site, 0)) + 1
	_seen = {"round": mm.round_number, "attack": mm.score_attack, "defense": mm.score_defense, "half": mm._halftime_swapped}

## Chooses each side's plan for the round and shares it out so no two bots want the same spot: a different way in
## for every attacker, a job for each (entry, utility, lurker, long angle), a place for every defender, sometimes a ledge.
static func plan_round(mm: Node, attackers: Array[String], defenders: Array[String]) -> void:
	calls.clear()
	posts_at = Vector3.INF
	cue = {"id": "", "tick": 0, "fakes": 0}
	dealt = {}
	_learn(mm)
	atk_plan = _pick(ATK_PLANS, "attack", mm.round_number)
	def_plan = _pick(DEF_PLANS, "defense", mm.round_number)
	if atk_plan == "rush_a":
		atk_site = "A"
	elif atk_plan == "rush_b":
		atk_site = "B"
	else:
		atk_site = "A" if randf() * (float(site_w["A"]) + float(site_w["B"])) < float(site_w["A"]) else "B"
	mm.attack_target_site = atk_site
	atk_rotated = false
	atk_count = attackers.size()
	history.append({"round": mm.round_number, "attack": atk_plan, "defense": def_plan, "site": atk_site})
	var plan: Dictionary = mm.map.bot_plan
	var round_time := float(mm.config["round_time"])
	var other := "B" if atk_site == "A" else "A"
	var routes: Array = plan.get("routes", {}).get(atk_site, [])
	var lurks: Array = plan.get("lurk", []).duplicate()
	lurks.shuffle()
	var free_ledges: Array = mm.map.ledges.duplicate()
	free_ledges.shuffle()
	# the ways in are dealt out afresh every round: one each, but a rush goes in through two of them, side by side
	var order: Array = range(maxi(1, routes.size()))
	order.shuffle()
	if atk_plan.begins_with("rush"):
		order.resize(mini(2, order.size()))
	var hit_t := INF     # everyone staged leaves on the same second
	if atk_plan == "late":
		hit_t = round_time - randf_range(34.0, 52.0)
	elif atk_plan == "split":
		hit_t = round_time - randf_range(15.0, 24.0)
	elif atk_plan == "fake":
		hit_t = round_time - randf_range(17.0, 26.0)
	var jobs: Array[String] = ["entry", "util", "lurk", "long", ""]
	var n := 0
	for id in attackers:
		var br: BotBrain = mm._priv[id]["brain"]
		if br == null:
			continue
		br.slot = n
		br.route_i = order[n % order.size()]
		br.job = jobs[n % jobs.size()]
		br.lurk = {}
		br.ledge = {}
		br.stage = Vector3.INF
		br.team_order = ""
		br.order_by = ""
		br.order_anchor = Vector3.INF
		br.go_t = hit_t + 3.0 if br.job == "util" else hit_t   # off first: its smoke and flash land before the others are in
		br.fake_site = ""
		br._set_route(mm)
		if hit_t != INF and not br.route.is_empty():
			# late: spread out over the near half of the map; split and fake: outside the site, ready to go in together
			br.stage_i = 0 if atk_plan == "late" else maxi(0, br.route.size() - 2)
			br.stage = _wp(mm, br.route[br.stage_i])
		if atk_plan == "fake" and n >= 3:
			var theirs: Array = plan.get("routes", {}).get(other, [])
			if not theirs.is_empty():
				br.fake_site = other
				br.route = theirs[n % theirs.size()]
				br.stage_i = maxi(0, br.route.size() - 2)
				br.stage = _wp(mm, br.route[br.stage_i])
		# One attacker hangs back on a long angle for the first part of the round, another holds one until the hit
		if atk_plan in ["late", "split"] and not lurks.is_empty():
			if br.job == "lurk":
				br.lurk = lurks[0]
				br.lurk_until = round_time - 22.0 - randf() * 14.0
			elif br.job == "long" and atk_plan == "late":
				br.lurk = lurks[1 % lurks.size()]
				br.lurk_until = hit_t - 4.0
		n += 1
	# defence
	var stack := ""
	if def_plan == "stack_a":
		stack = "A"
	elif def_plan == "stack_b":
		stack = "B"
	var pushers := 2 if def_plan == "push" else 0
	var lane := Vector3.INF
	if pushers > 0:
		var seen_at := "A" if int(site_hits["A"]) + randi() % 2 > int(site_hits["B"]) else "B"   # the lane they have been using
		var ways: Array = plan.get("routes", {}).get(seen_at, [])
		if not ways.is_empty():
			var way: Array = ways[randi() % ways.size()]
			lane = _wp(mm, way[mini(1, way.size() - 1)])
	var per_site := {"A": 0, "B": 0, "mid": 0}
	var kept := false
	for id in defenders:
		var br: BotBrain = mm._priv[id]["brain"]
		if br == null:
			continue
		var key := "A" if br.role == "site_a" else ("B" if br.role == "site_b" else "mid")
		br.def_key = ""
		br.push = Vector3.INF
		br.push_until = INF
		if stack != "":
			# everyone on one site but a single player left to watch the other
			if key != stack and (key == "mid" or kept):
				br.def_key = stack
			elif key != stack:
				kept = true
		elif def_plan == "retake" and key != "mid" and int(per_site[key]) >= 1:
			br.def_key = "mid"
		if br.def_key != "":
			key = br.def_key
		br.slot = per_site[key]
		per_site[key] += 1
		br.ledge = {}
		br.team_order = ""
		br.order_by = ""
		br.order_anchor = Vector3.INF
		if pushers > 0 and lane != Vector3.INF and key != "mid":
			pushers -= 1
			br.push = lane
			br.push_until = round_time - randf_range(18.0, 28.0)
			continue
		# Defenders actively take ledges near their site for vertical angles
		if key != "mid" and randf() < 0.70:
			var home: Vector3 = mm.map.site(key).get("center", Vector3.ZERO)
			for l: Dictionary in free_ledges:
				if l["pos"].distance_to(home) < 30.0:
					br.ledge = l
					free_ledges.erase(l)
					break

## Once the buying is done: who gets what of the plan, by what is in their hands. The guns for close quarters take the ways in
## that no long street looks into and go first; the scoped rifles take the long angles, the ledges and the corners with a view.
static func _settle(mm: Node, team: String) -> void:
	dealt[team] = true
	var groups := {}                # defenders change places only with whoever holds the same area
	for id: String in mm.team_ids(team):
		var br: BotBrain = mm._priv[id]["brain"]
		var c: Dictionary = mm.combatants[id]
		if br == null or not c["alive"] or br.team_order != "":
			continue
		var area := "" if team == "attack" else (br.def_key if br.def_key != "" else br.role)
		if not groups.has(area):
			groups[area] = []
		groups[area].append([float(REACH.get(_gun(c), 99.0)), br, bool(c["has_bomb"])])
	var what: Array[String] = ["slot", "ledge", "push", "push_until"]
	if team == "attack":
		what = ["slot", "ledge", "job", "route_i", "route", "stage_i", "stage", "go_t", "fake_site", "lurk", "lurk_until"]
	for area: String in groups:
		var who: Array = groups[area]
		var parts: Array = []       # [how far one has to be able to shoot there, {what it is}]
		for w: Array in who:
			var part := {}
			for k in what:
				part[k] = w[1].get(k)
			parts.append([_range_of(mm, team, area, part), part])
		var by_range := func(a: Array, b: Array) -> bool: return a[0] < b[0]
		who.sort_custom(by_range)
		parts.sort_custom(by_range)
		for i in who.size():
			if who[i][2]:
				who.insert(mini(2, who.size() - 1), who.pop_at(i)) # the bomb goes in neither first nor last
				break
		for i in who.size():
			for k in what:
				who[i][1].set(k, parts[i][1][k])
			if who[i][0] < 30.0:
				who[i][1].ledge = {} # up there is no place for a gun that has to get close

## How long the looks are that a part of the plan is about.
static func _range_of(mm: Node, team: String, area: String, part: Dictionary) -> float:
	if not part["ledge"].is_empty():
		return 60.0
	if team == "defense":
		var key: String = {"site_a": "A", "site_b": "B"}.get(area, area)
		var holds: Array = mm.map.bot_plan.get("holds", {}).get(key, [])
		return 20.0 if holds.is_empty() else float(_fit(mm.map, holds[int(part["slot"]) % holds.size()])["view"])
	if not part["lurk"].is_empty():
		return 60.0
	var far: float = {"entry": 0.0, "util": 8.0, "": 12.0}.get(part["job"], 40.0)
	for id: Variant in part["route"]:
		for l: Dictionary in mm.map.sightlines:
			if _to_line(_wp(mm, id), l["a"], l["b"]) < 4.0:
				far += 3.0
	return far

## Metres from `p` to the line from `a` to `b`.
static func _to_line(p: Vector3, a: Vector3, b: Vector3) -> float:
	return p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b))

func _set_route(mm: Node) -> void:
	var routes: Array = mm.map.bot_plan.get("routes", {}).get(atk_site, [])
	route = routes[route_i % routes.size()] if not routes.is_empty() else []
	nav_goal = Vector3.INF

## Alerts living allies within 34 m when a teammate dies; the two nearest swing on the killer to trade the kill (see _trade).
static func note_death(mm: Node, victim_id: String, killer_id: String, killer_pos: Vector3) -> void:
	if victim_id == "" or killer_id == "" or killer_id == victim_id:
		return
	var vic: Dictionary = mm.combatants.get(victim_id, {})
	if vic.is_empty():
		return
	var team: String = str(vic.get("team", ""))
	if team != "attack" and team != "defense":
		return
	var vpos: Vector3 = vic["pos"]
	calls[team] = {"pos": killer_pos, "tick": mm.tick, "bomb": bool(vic.get("has_bomb", false))}
	var near: Array = [] # who could swing on the killer: [metres away, brain]
	for id: String in mm.team_ids(team):
		var o: Dictionary = mm.combatants.get(id, {})
		var br: BotBrain = mm._priv.get(id, {}).get("brain")
		if br == null or o.is_empty() or not o["alive"]:
			continue
		if _xz(o["pos"], vpos) <= 34.0 or _xz(o["pos"], killer_pos) <= 34.0:
			br.heard = killer_pos
			br.heard_t = maxf(br.heard_t, 4.5)
			br.alert = maxf(br.alert, 3.5)
			if br.last_known == Vector3.INF or br.last_known_t < 2.0:
				br.last_known = killer_pos
				br.last_known_t = 5.5
			if minf(_xz(o["pos"], vpos), _xz(o["pos"], killer_pos)) < 24.0 and br._knows(mm, "trade"):
				near.append([_xz(o["pos"], killer_pos), br])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for t: Array in near.slice(0, 2):
		t[1].trade_at = killer_pos
		t[1].trade_t = 3.5

## Applies a human teammate's tactical order (go_a, go_b, mid, follow, hold) to all living bots on that team.
static func apply_team_order(mm: Node, team: String, order: String, sender_id: String) -> void:
	var sender: Dictionary = mm.combatants.get(sender_id, {})
	if sender.is_empty():
		return
	if team == "attack" and order in ["go_a", "go_b"]:
		atk_site = "A" if order == "go_a" else "B"
		atk_rotated = true
		mm.attack_target_site = atk_site
	var idx := 0
	for id: String in mm.team_ids(team):
		var c: Dictionary = mm.combatants.get(id, {})
		var br: BotBrain = mm._priv.get(id, {}).get("brain")
		if br == null or c.is_empty() or not c["alive"]:
			continue
		br.team_order = order
		br.order_by = sender_id
		br.order_anchor = c["pos"]
		br.stage = Vector3.INF
		br.fake_site = ""
		br.lurk = {}
		br.push = Vector3.INF
		br.ledge = {}
		br.nav_goal = Vector3.INF
		br.slot = idx
		if team == "attack":
			if order in ["go_a", "go_b"]:
				br.route_i = idx
				br._set_route(mm)
		else:
			if order in ["go_a", "go_b", "mid"]:
				br.def_key = "A" if order == "go_a" else ("B" if order == "go_b" else "mid")
		idx += 1

## What to buy this round. Respects economy calls: "eco" saves everything, "half_buy" keeps a $2000 cushion and skips
## heavy rifles, "full_buy" spends without a cushion. Default keeps a next-round cushion automatically.
func choose_purchases(c: Dictionary, eco_order: String = "") -> Array[String]:
	if eco_order == "eco":
		return []
	var items: Array[String] = []
	var budget: int = c["money"]
	var eco: Dictionary = WeaponDB.ECONOMY
	var cost := func(id: String) -> int: return int(WeaponDB.WEAPONS[id]["cost"])
	var keys: Dictionary = MatchManager.NADE_KEYS
	var list: Array[String] = ["smoke", "flash", "molly", "flash", "smoke", "molly"]
	if c["team"] == "defense":
		list = ["molly", "smoke", "flash", "smoke", "molly", "flash"]
	if eco_order == "half_buy":
		var floor_cash := 2000
		if c["primary_weapon"] == "":
			for cand: String in ["merlin", "brecha", "acor"]:
				if budget - cost.call(cand) >= floor_cash:
					items.append(cand)
					budget -= cost.call(cand)
					break
		if c["primary_weapon"] == "" and items.is_empty() and c["secondary_weapon"] == WeaponDB.STARTER_WEAPON:
			var side_h: String = ["estalo", "fagulha"][rng.randi() % 2]
			if budget - cost.call(side_h) >= floor_cash:
				items.append(side_h)
				budget -= cost.call(side_h)
		if c["team"] == "defense" and index == 0 and not c["has_defuse_kit"] and budget - int(eco["defuse_kit_cost"]) >= floor_cash:
			items.append("defuse_kit")
			budget -= int(eco["defuse_kit_cost"])
		var have_h := {}
		var bought_util := 0
		for item: String in ["flash", "smoke"]:
			var price := int(eco[item + "_cost"])
			var n: int = have_h.get(item, int(c[keys[item]]))
			if n < int(WeaponDB.GRENADE_CAPS[item]) and (budget - price >= floor_cash or (bought_util == 0 and budget >= 1000 and budget < floor_cash)):
				items.append(item)
				budget -= price
				bought_util += 1
				n += 1
			have_h[item] = n
		return items
	var full := eco_order == "full_buy"
	if c["primary_weapon"] in ["", "merlin"]:
		var pick := ""
		if budget >= cost.call("peregrine") + (0 if full else 1000) and rng.randf() < (0.6 if full else 0.4):
			pick = "peregrine"
		elif role != "mid" and budget >= cost.call("harrier") + (0 if full else 600):
			pick = "harrier"
		elif budget >= cost.call("kestrel") + (0 if full else 900):
			pick = "kestrel"
		elif c["primary_weapon"] == "" and budget >= cost.call("merlin") and rng.randf() >= PRECISION_SHARE:
			pick = "merlin"
		if pick not in ["", "merlin"] and rng.randf() < PRECISION_SHARE:
			var other: String = ["acor", "brecha", "virote"][rng.randi() % 3]
			if budget >= cost.call(other) + (0 if full else 900):
				pick = other
		if pick != "":
			items.append(pick)
			budget -= cost.call(pick)
	# A better sidearm: in a round without a rifle if two throwables still fit, otherwise only from money to spare
	if c["secondary_weapon"] == WeaponDB.STARTER_WEAPON:
		var side: String = ["estalo", "fagulha"][rng.randi() % 2]
		var pair := int(eco["smoke_cost"]) + int(eco["molly_cost"] if c["team"] == "defense" else eco["flash_cost"])
		var keep := 0 if full else (pair if c["primary_weapon"] == "" and items.is_empty() else 3000)
		if budget - cost.call(side) >= keep:
			items.append(side)
			budget -= cost.call(side)
	# One kit for sure; the others only when it leaves two throwables (or always on full buy)
	if c["team"] == "defense" and not c["has_defuse_kit"] and budget >= int(eco["defuse_kit_cost"]) + (0 if full or index == 0 else int(eco["molly_cost"]) + int(eco["smoke_cost"])):
		items.append("defuse_kit")
		budget -= int(eco["defuse_kit_cost"])
	var have := {}
	for i in list.size():
		var item := list[i]
		var price := int(eco[item + "_cost"])
		var n: int = have.get(item, int(c[keys[item]]))
		var util_keep := 0 if full or items.count("smoke") + items.count("flash") + items.count("molly") < 2 else 1500
		if n < int(WeaponDB.GRENADE_CAPS[item]) and budget - price >= util_keep:
			items.append(item)
			budget -= price
			n += 1
		have[item] = n
	return items

static func _xz(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## The error of the next shot. Harder on a target that is moving and one that is far.
func _roll_aim(skill: Dictionary, target_speed: float = 0.0, dist: float = 0.0, shaken: float = 1.0) -> void:
	# Two rolls summed: mostly near the middle, now and then a wide one
	var err: float = float(skill["aim_error"]) * shaken * (1.0 + float(skill["move_miss"]) * minf(1.5, target_speed / MoveSim.SPRINT_SPEED)
		+ float(skill["dist_miss"]) * minf(2.0, dist / 40.0))
	aim_yaw = (rng.randf() + rng.randf() - 1.0) * err
	aim_pitch = (rng.randf() + rng.randf() - 1.0) * err
	aim_head = rng.randf() < float(skill["headshot"])

func _sees(mm: Node, eye: Vector3, o: Dictionary) -> bool:
	var dest: Vector3 = o["pos"] + Vector3(0, MoveSim.eye_for(o["crouching"], o["move_state"] == "sliding") - 0.15, 0)
	var diff := dest - eye
	var dist := diff.length()
	if dist < 0.5:
		return true
	if dist > 78.0 or mm.fog_hides(eye, dest):
		return false
	if mm.map.raycast(eye, diff / dist, dist - 0.3):
		return false
	return dist < SMOKE_REACH_M or not mm.smoke_blocks(eye, dest)

## Looks around (a few times a second, not every tick): the nearest enemy in view, shots heard, friends too close.
func _scan(mm: Node, c: Dictionary, eye: Vector3, skill: Dictionary) -> void:
	var pos: Vector3 = c["pos"]
	var my_id: String = c["id"]
	var best := ""
	var best_d := INF
	crowd_right = 0.0
	for id: String in mm.combatants.keys():
		if id == my_id:
			continue
		var o: Dictionary = mm.combatants[id]
		if not o["alive"]:
			continue
		var to: Vector3 = o["pos"] - pos
		var dist := to.length()
		if not mm.are_enemies(my_id, id):
			# Do not stand in a friend's boots
			if dist < 1.3 and absf(to.y) < 1.5:
				var side := cos(c["yaw"]) * to.x - sin(c["yaw"]) * to.z
				crowd_right = -0.7 if side > 0.0 or (side == 0.0 and my_id < id) else 0.7
			continue
		if dist < GUNSHOT_M and mm.tick - int(o.get("shot_tick", -999)) < 14:
			heard = o["pos"]
			heard_t = 2.5
		if dist >= best_d:
			continue
		var loud: bool = Vector2(o["vel"].x, o["vel"].z).length() > 3.6 or o["move_state"] != "grounded"
		var noticed: bool = (dist < EARSHOT_M and loud) or dist < 2.5 or alert > 0.0 or id == last_enemy_id \
			or absf(angle_difference(c["yaw"], atan2(-to.x, -to.z))) < float(skill["fov"])
		if noticed and _sees(mm, eye, o):
			best_d = dist
			best = id
	enemy_id = best
	enemy_dist = best_d
	if best != "":
		var e: Dictionary = mm.combatants[best]
		calls[c["team"]] = {"pos": e["pos"], "tick": mm.tick, "bomb": e["has_bomb"]}
		if mm.mode != "snd":
			return
		# Two on one: whoever is close by and has nobody in view comes to help
		for id: String in mm.team_ids(c["team"]):
			var br: BotBrain = mm._priv[id]["brain"]
			var o: Dictionary = mm.combatants[id]
			if br != null and id != my_id and o["alive"] and br.enemy_id == "" and _xz(o["pos"], pos) < 16.0 and br._knows(mm, "join"):
				br.trade_at = e["pos"]
				br.trade_t = maxf(br.trade_t, 1.0)

func _closest_of_team(mm: Node, c: Dictionary, to: Vector3) -> bool:
	var mine := _xz(c["pos"], to)
	for o: Dictionary in mm.combatants.values():
		if o["alive"] and o["team"] == c["team"] and o["id"] != c["id"] and _xz(o["pos"], to) < mine - 0.5:
			return false
	return true

func _use_spot(map: MapData, s: Dictionary) -> void:
	var f := _fit(map, s)
	g_pos = f["pos"]
	g_look = f["look"]
	g_crouch = f["crouch"]

## Where this bot should be and what it should be doing there.
func _decide(mm: Node, c: Dictionary, dt: float, has_enemy: bool) -> void:
	g_pos = Vector3.INF
	g_via = []
	g_look = Vector3.INF
	g_face = Vector3.INF
	g_crouch = false
	g_interact = false
	g_quiet = false
	last_known_t -= dt
	trade_t -= dt
	if mm.mode == "snd" and mm.phase == "live" and not dealt.has(c["team"]):
		_settle(mm, c["team"])
	if mm.mode != "snd" and not (mm.tutorial and c["team"] == "attack"):
		_decide_roam(mm, c, dt)
	elif c["team"] == "attack":
		_decide_attack(mm, c, has_enemy)
	else:
		_decide_defence(mm, c, dt, has_enemy)

## Free for all: after whoever got away, towards shooting close by, otherwise from place to place. Once the ash is closing the
## shooting is all round, and the way leads along the edge of it and back in (zone_run), not through the middle.
func _decide_roam(mm: Node, c: Dictionary, dt: float) -> void:
	var map: MapData = mm.map
	var pos: Vector3 = c["pos"]
	if last_known != Vector3.INF and last_known_t > 0.0 and _xz(last_known, pos) > 3.0:
		g_pos = last_known
		return
	last_known = Vector3.INF
	roam_t -= dt
	if not mm.safe_zone["active"] and heard_t > 0.0 and heard != Vector3.INF and _xz(heard, pos) > 6.0 and _knows(mm, "hunt"):
		roam = heard
		roam_t = 8.0
	if roam == Vector3.INF or roam_t <= 0.0 or _xz(roam, pos) < 3.0:
		roam = map.wp_pos[rng.randi() % map.wp_pos.size()] if not map.wp_pos.is_empty() else pos
		roam_t = 25.0
	g_pos = roam

## With the bomb down only an order to follow still counts, and an order to hold that was given since: true if there is one.
func _late_order(mm: Node, c: Dictionary) -> bool:
	if team_order == "follow":
		return _follow_leader(mm, c)
	var down := float(mm.bomb.get("fuse_total", 40.0)) - float(mm.bomb["fuse"])
	if team_order != "hold" or mm.tick - int(mm.team_orders.get(c["team"], {}).get("tick", -99999)) > down * 60.0:
		return false
	g_pos = order_anchor
	g_look = mm.bomb["pos"] + Vector3(0, 0.9, 0)
	g_quiet = true
	return true

## Walks with the player who gave the order, a few steps off and each watching another way.
func _follow_leader(mm: Node, c: Dictionary) -> bool:
	var leader: Dictionary = mm.combatants.get(order_by, {})
	if leader.is_empty() or not leader["alive"] or order_by == c["id"]:
		return false
	var ang := float(slot) * 1.2 + 0.6
	var off := Vector3(cos(ang), 0.0, sin(ang))
	var lead: Vector3 = leader["pos"]
	g_pos = lead + off * (3.5 + float(slot % 2) * 1.2)
	if not mm.map.clear_line(lead + Vector3(0, 1, 0), g_pos + Vector3(0, 1, 0), 0.0):
		g_pos = lead if _xz(lead, c["pos"]) > 3.5 or absf(lead.y - c["pos"].y) > 1.5 else c["pos"]
	g_look = g_pos + off * 12.0
	g_quiet = bool(leader["crouching"])
	return true

func _decide_attack(mm: Node, c: Dictionary, has_enemy: bool) -> void:
	var map: MapData = mm.map
	var pos: Vector3 = c["pos"]
	var bomb: Dictionary = mm.bomb
	var plan: Dictionary = map.bot_plan
	if bomb["status"] == "planted":
		if _heard_defuse(mm, pos) >= 0.0 or not _late_order(mm, c):
			_guard(mm, c, has_enemy)
		return
	if bomb["status"] == "dropped" and team_order != "hold" and _closest_of_team(mm, c, bomb["pos"]):
		g_pos = bomb["pos"]
		return
	if _trade(mm, c, has_enemy):
		return
	# An order to wait stands until the clock says plant now or never (unless a person has the bomb: then it is theirs to say)
	var carrier: Dictionary = mm.combatants.get(bomb["carrier_id"], {})
	if team_order in ["hold", "mid"] and mm.phase == "live" and mm.phase_timer < LAST_CALL_SEC and bool(carrier.get("is_bot", false)):
		team_order = ""
	if team_order == "hold":
		g_pos = order_anchor if order_anchor != Vector3.INF else pos
		g_quiet = true
		return
	if team_order == "follow":
		if c["has_bomb"] and not map.site_at(pos).is_empty() and (not has_enemy or mm.phase_timer < 10.0):
			g_interact = true
			g_crouch = true
			return
		if _follow_leader(mm, c):
			return
	if team_order == "mid":
		_hold(mm, c, "mid", has_enemy)
		return
	_follow_carrier(mm, c)
	var site: Dictionary = map.site(atk_site)
	var early: bool = mm.phase == "live" and mm.phase_timer > maxf(go_t, 40.0)
	if early and stage != Vector3.INF and (fake_site != "" or not c["has_bomb"] or atk_plan != "fake") and (lurk.is_empty() or c["has_bomb"]):
		# Not yet: wait where the plan says, out of sight and quiet, until the side goes together
		g_pos = stage
		g_via = route.slice(0, stage_i + 1)   # the whole route would walk it through the site and back
		g_quiet = _xz(stage, pos) < 12.0
		if fake_site != "":
			g_look = map.site(fake_site).get("center", Vector3.INF)
			g_quiet = false   # a fake is meant to be heard, and seen
			var there := _xz(g_look, pos)
			if c["smokes"] > 0 and nade_type == "" and there > 11.0 and there < 28.0:
				_start_nade("smoke", g_look)
		return
	if fake_site != "" and not early:
		fake_site = ""        # the show is over: in with the rest
		_set_route(mm)
	var plant := _plant_spot(mm, site.get("center", pos))
	if c["has_bomb"]:
		var here: Dictionary = map.site_at(pos)
		if not here.is_empty() and here["id"] == atk_site and (_xz(plant, pos) < 1.3 or mm.phase_timer < 25.0):
			# Plant. With an enemy in view only when the clock leaves no choice.
			g_interact = not has_enemy or mm.phase_timer < 10.0
			g_crouch = true
			g_pos = Vector3.INF
			return
		g_pos = plant
		g_via = route
		return
	if not lurk.is_empty() and mm.phase == "live" and mm.phase_timer > lurk_until:
		_use_spot(map, lurk)
		g_quiet = true
		return
	# Take the site and cover the plant, each from a corner of their own that watches it
	_find_posts(map, plant, plan.get("postPlant", {}).get(atk_site, []))
	var p := _take_post(mm, c)
	g_pos = p.get("pos", plant)
	g_look = _watch(mm, c, p)
	g_via = route

const LAST_CALL_SEC := 38.0
const SIDE_COST := 8.0

## After the plant: a corner each, all of them looking at the bomb from different sides. A defuse that is heard brings one of
## them out at once and the rest only when there is no time left to find out whether it was real.
func _guard(mm: Node, c: Dictionary, has_enemy: bool) -> void:
	var pos: Vector3 = c["pos"]
	var at: Vector3 = mm.bomb["pos"]
	_find_posts(mm.map, at, mm.map.bot_plan.get("postPlant", {}).get(mm.bomb["site"], []))
	var on := _heard_defuse(mm, pos)
	if on < 0.0 and float(mm.bomb["fuse"]) < 3.5 and _knows(mm, "save"):
		_clear_off(mm, c) # nobody can defuse it any more
		return
	if on >= 0.0:
		var sees: bool = mm.map.clear_line(pos + Vector3(0, MoveSim.EYE_HEIGHT, 0), at + Vector3(0, 0.7, 0), 0.5) and not mm.smoke_blocks(pos + Vector3(0, 1.5, 0), at + Vector3(0, 0.7, 0))
		if sees and _xz(at, pos) < float(REACH.get(_gun(c), 40.0)) * 1.3:
			g_look = at + Vector3(0, 0.9, 0) # the shot is there from here, and nothing they do elsewhere matters more
			heard_t = 0.0
			last_known_t = minf(last_known_t, 4.0)
			return
		var late: bool = on + _xz(at, pos) / 6.0 > 2.6
		if _closest_of_team(mm, c, at) or (late and on > 0.4 + 0.5 * int(cue["fakes"])) or not _knows(mm, "fake"):
			g_pos = at
			g_face = at + Vector3(0, 0.9, 0)
			return
	if _xz(trade_at, at) < 24.0 and _trade(mm, c, has_enemy): # (nobody is drawn away from the bomb)
		return
	var p := _take_post(mm, c)
	g_pos = p.get("pos", at + Vector3(4.0 if slot % 2 == 0 else -4.0, 0, 4.0))
	g_look = _watch(mm, c, p) if on < 0.0 else at + Vector3(0, 0.9, 0)

## Seconds a defuse has been heard by somebody at `pos`; -1 while nobody is at it, or it is too far to hear.
func _heard_defuse(mm: Node, pos: Vector3) -> float:
	var who: String = mm.bomb["defuser_id"]
	if who != cue["id"]:
		if who == "" and bool(mm.combatants.get(cue["id"], {}).get("alive", false)):
			cue["fakes"] += 1 # let go of it alive: that was a fake, and the next one draws fewer people out
		cue["id"] = who
		cue["tick"] = mm.tick
	if who == "" or _xz(mm.bomb["pos"], pos) > DEFUSE_EAR_M:
		return -1.0
	return float(mm.tick - int(cue["tick"])) / 60.0

## A team-mate has just been shot: the two nearest swing on whoever did it, while that gun is still empty.
func _trade(mm: Node, c: Dictionary, has_enemy: bool) -> bool:
	if trade_t <= 0.0 or has_enemy or c["has_bomb"] or team_order == "hold":
		return false
	if _xz(trade_at, c["pos"]) < 2.5:
		trade_t = 0.0
		return false
	g_pos = trade_at
	g_face = trade_at + Vector3(0, 1.4, 0)
	return true

## Everywhere a bomb at `at` can be watched from: the spots of the map file that still see it, and the waypoints that do, each
## pushed against the nearest wall. "walls" is how many of eight sides are covered. Worked out once for each place, about 3 ms.
static func _find_posts(map: MapData, at: Vector3, authored: Array) -> void:
	if posts_at.distance_to(at) < 2.0:
		return
	posts_at = at
	posts = []
	taken = {"attack": {}, "defense": {}}
	var low := at + Vector3(0, 0.7, 0)
	var from: Array = authored.map(func(s: Dictionary) -> Vector3: return _fit(map, s)["pos"])
	from.append_array(map.wp_pos)
	for p: Vector3 in from:
		var far := p.distance_to(at)
		if far < 6.0 or far > 34.0 or not map.clear_line(p + Vector3(0, MoveSim.EYE_HEIGHT, 0), low, 0.5):
			continue
		var walls := 0
		var near := 3.0
		var side := Vector3.ZERO
		for k in 8:
			var d := Vector3(cos(TAU * k / 8.0), 0.0, sin(TAU * k / 8.0))
			if map.raycast(p + Vector3(0, 1.1, 0), d, 3.0):
				walls += 1
				if map.hit_dist < near:
					near = map.hit_dist
					side = d
		if near > 0.7 and side != Vector3.ZERO:
			var q := p + side * (near - 0.55)
			if absf(map.floor_below(q + Vector3(0, 0.3, 0)) - p.y) < 0.3 and MoveSim.fits(map, q) and map.clear_line(q + Vector3(0, MoveSim.EYE_HEIGHT, 0), low, 0.5):
				p = q
		if posts.all(func(o: Dictionary) -> bool: return o["pos"].distance_to(p) > 3.0):
			posts.append({"id": posts.size(), "pos": p, "far": p.distance_to(at), "walls": walls, "seen": -1})

## The best post nobody else has: near, covered, and looking at the bomb from another side than the team-mates' posts do.
## A rifle likes it further off, a gun for close quarters nearer.
func _take_post(mm: Node, c: Dictionary) -> Dictionary:
	var mine := -1
	var held: Dictionary = taken[c["team"]]
	var others: Array[Dictionary] = []
	for i: int in held.keys():
		if held[i] == c["id"]:
			mine = i
		elif bool(mm.combatants.get(held[i], {}).get("alive", false)):
			others.append(posts[i])
		else:
			held.erase(i)
	if mine >= 0:
		return posts[mine]
	var best := {}
	var best_cost := INF
	var reach: float = REACH.get(_gun(c), INF)
	if job == "entry" and mm.bomb["status"] != "planted":
		reach = minf(reach, 12.0) # the first one in goes right in
	# With their backs to the way they came from, the way the others come from in front of them
	var spawns: Array[Vector3] = mm.map.defense_spawns if c["team"] == "attack" else mm.map.attack_spawns
	var theirs := (spawns[0] - posts_at) * Vector3(1, 0, 1) if not spawns.is_empty() else Vector3.ZERO
	for p: Dictionary in posts:
		var cost: float = p["pos"].distance_to(c["pos"]) * 0.6 - float(p["walls"]) * 1.5
		cost += SIDE_COST * maxf(0.0, theirs.normalized().dot(((p["pos"] - posts_at) * Vector3(1, 0, 1)).normalized()))
		cost += maxf(0.0, float(p["far"]) - reach) if reach < INF else absf(float(p["far"]) - 18.0) * 0.5
		var a := atan2(p["pos"].x - posts_at.x, p["pos"].z - posts_at.z)
		for o in others:
			if o["pos"].distance_to(p["pos"]) < 5.0:
				cost += 40.0
			elif absf(angle_difference(a, atan2(o["pos"].x - posts_at.x, o["pos"].z - posts_at.z))) < 0.7:
				cost += 10.0
		if cost < best_cost:
			best_cost = cost
			best = p
	if not best.is_empty():
		held[best["id"]] = c["id"]
	return best

## What to look at from a post: not the bomb, that is only a sound away, but the place where whoever comes for it first walks into
## view, on the way from their side of the map or from the other site. Each post watches another of those ways if it sees one.
func _watch(mm: Node, c: Dictionary, p: Dictionary) -> Vector3:
	var map: MapData = mm.map
	var bomb := posts_at + Vector3(0, 0.9, 0)
	if p.is_empty() or not _knows(mm, "watch"):
		return bomb
	if not p.has("watch"):
		p["watch"] = bomb
		var eye: Vector3 = p["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0)
		var from: Array[Vector3] = (map.defense_spawns if c["team"] == "attack" else map.attack_spawns).slice(0, 1)
		for id: String in ["A", "B"]:
			var centre: Vector3 = map.site(id).get("center", posts_at)
			if _xz(centre, posts_at) > 30.0:
				from.append(centre)
		for k in from.size():
			for i in map.find_path(map.nearest_wp(from[(int(p["id"]) + k) % from.size()]), map.nearest_wp(posts_at)):
				var w := map.wp_pos[i] + Vector3(0, 1.3, 0)
				if w.distance_to(eye) > 4.0 and w.distance_to(eye) < 45.0 and map.clear_line(eye, w, 0.4):
					p["watch"] = w
					return w
	return p["watch"]

## What it fights with: the rifle, or without one the sidearm.
static func _gun(c: Dictionary) -> String:
	return c["primary_weapon"] if c["primary_weapon"] != "" else c["secondary_weapon"]

func _decide_defence(mm: Node, c: Dictionary, dt: float, has_enemy: bool) -> void:
	var map: MapData = mm.map
	if mm.bomb["status"] == "planted":
		# (an order to wait is kept for as long as there is time to wait)
		if float(mm.bomb["fuse"]) < _defuse_time(c) + _xz(mm.bomb["pos"], c["pos"]) / 6.0 + 6.0 or not _late_order(mm, c):
			_retake(mm, c, dt, has_enemy)
		return
	if _trade(mm, c, has_enemy):
		return
	if team_order == "hold":
		g_pos = order_anchor if order_anchor != Vector3.INF else c["pos"]
		g_quiet = true
		return
	if team_order == "follow" and _follow_leader(mm, c):
		return
	var key := "A" if role == "site_a" else ("B" if role == "site_b" else "mid")
	if def_key != "":
		key = def_key
	if push != Vector3.INF and mm.phase == "live" and mm.phase_timer > push_until and not has_enemy:
		# Out to meet them on the way in, then back to the site
		g_pos = push
		return
	# Rotate on a call: the mid player goes where the enemy was seen, everyone goes when the bomb was seen
	var call: Dictionary = calls.get("defense", {})
	if not call.is_empty() and mm.tick - int(call["tick"]) < 480:
		var da: float = call["pos"].distance_to(map.site("A").get("center", Vector3.ZERO))
		var db: float = call["pos"].distance_to(map.site("B").get("center", Vector3.ZERO))
		if minf(da, db) < 32.0 and ((key == "mid" and team_order == "") or call["bomb"]):
			var called := "A" if da < db else "B"
			if called != key:
				key = called
				slot += 2 # not the corners the anchors already hold
				_hold(mm, c, key, has_enemy)
				slot -= 2
				return
	_hold(mm, c, key, has_enemy)

func _defuse_time(c: Dictionary) -> float:
	return 3.5 if c["has_defuse_kit"] else 5.5

## Taking a site back: wait for each other just outside, look into every corner that sees the bomb, then one of them defuses
## and the rest watch over it. All of it only for as long as the fuse allows.
func _retake(mm: Node, c: Dictionary, dt: float, has_enemy: bool) -> void:
	var map: MapData = mm.map
	var pos: Vector3 = c["pos"]
	var bomb: Dictionary = mm.bomb
	var at: Vector3 = bomb["pos"]
	var d := _xz(at, pos)
	var foes := int(mm.get_alive_counts()["attack"])
	var need := _defuse_time(c) * (1.0 - float(c["defusing"]))
	var fuse := float(bomb["fuse"])
	var by: String = bomb["defuser_id"]
	var mine: bool = by == c["id"] and float(c["defusing"]) > 0.0
	_find_posts(map, at, map.bot_plan.get("postPlant", {}).get(bomb["site"], []))
	var threat := Vector3.INF
	var call: Dictionary = calls.get("defense", {})
	if last_known != Vector3.INF and last_known_t > 0.0 and _xz(last_known, at) < 28.0:
		threat = last_known
	elif heard != Vector3.INF and heard_t > 0.0 and _xz(heard, at) < 26.0:
		threat = heard
	elif not call.is_empty() and mm.tick - int(call["tick"]) < 300 and _xz(call["pos"], at) < 28.0:
		threat = call["pos"]
	if fuse < need + d / 7.0 - 0.3 and _knows(mm, "save"):
		_clear_off(mm, c) # too late: whoever lives keeps their gun for the next round
		return
	var stick := foes == 0 or fuse <= need + d / 6.0 + 2.0
	if stick and (by == "" or by == c["id"]):
		g_pos = at
		if d < 1.9 and absf(at.y - pos.y) < 1.5:
			g_interact = not has_enemy or fuse < need + 1.5 or foes == 0
			g_crouch = true
		return
	if has_enemy:
		return
	if by != "" and by != c["id"]:
		# Somebody is at it: keep whoever comes for them busy, or watch from a corner
		if threat != Vector3.INF:
			g_pos = threat
			g_face = threat + Vector3(0, 1.4, 0)
			return
		g_pos = _take_post(mm, c).get("pos", at + Vector3(strafe_dir * 4.5, 0, -3.5))
		g_look = at + Vector3(0, 0.9, 0)
		return
	if threat != Vector3.INF and not mine:
		g_pos = threat
		g_face = threat + Vector3(0, 1.4, 0)
		return
	var spare := fuse - need - d / 6.0
	# Not one after the other: the first to get near waits for whoever is still on the way
	if d > 13.0 and d < 24.0 and spare > 12.0 and _mates_behind(mm, c, at, d) and _knows(mm, "regroup"):
		g_look = at + Vector3(0, 1.2, 0)
		g_quiet = true
		return
	if spare > 4.0 and not mine:
		var corner := _next_corner(mm, c)
		if not corner.is_empty():
			g_face = corner["pos"] + Vector3(0, 1.3, 0)
			g_pos = corner["pos"] if d < 7.0 or not map.clear_line(pos + Vector3(0, 1.5, 0), g_face, 0.6) else at
			return
	if _is_defuser(mm, c, at):
		g_pos = at
		if d < 1.9 and absf(at.y - pos.y) < 1.5:
			# With time to spare a good one lets them hear it start, and listens for who comes
			if not tapped and spare > 7.0 and _knows(mm, "tap"):
				tapped = true
				tap_t = 2.2
			tap_t -= dt
			g_interact = tap_t <= 0.0 or tap_t > 1.7
			g_crouch = true
			if not g_interact:
				g_pos = Vector3.INF
				g_look = _likely_corner(pos)
		return
	g_pos = _take_post(mm, c).get("pos", at + Vector3(strafe_dir * 4.5, 0, -3.5))
	g_look = at + Vector3(0, 0.9, 0)

## Out of reach of the blast.
func _clear_off(mm: Node, c: Dictionary) -> void:
	g_pos = c["pos"]
	if _xz(mm.bomb["pos"], c["pos"]) > BLAST_M:
		return
	var best := INF
	for w: Vector3 in mm.map.wp_pos:
		if w.distance_to(c["pos"]) < best and _xz(w, mm.bomb["pos"]) > BLAST_M:
			best = w.distance_to(c["pos"])
			g_pos = w

## Is a living team-mate still on the way to `at`, further off than this one but not from the other end of the map?
func _mates_behind(mm: Node, c: Dictionary, at: Vector3, d: float) -> bool:
	for o: Dictionary in mm.combatants.values():
		if o["alive"] and o["team"] == c["team"] and o["id"] != c["id"]:
			var od := _xz(o["pos"], at)
			if od > d + 4.0 and od < 55.0:
				return true
	return false

## The nearest corner near the bomb that nobody on the side has looked into since the plant, and no team-mate is on. Whatever
## this bot has in front of it on the way counts as looked into.
func _next_corner(mm: Node, c: Dictionary) -> Dictionary:
	var eye: Vector3 = c["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0)
	var held: Dictionary = taken["defense"]
	var best := {}
	var best_d := INF
	for p: Dictionary in posts:
		if p["seen"] >= 0 or p["far"] > 22.0 or (p["walls"] < 3 and p["far"] > 14.0):
			continue
		var to: Vector3 = p["pos"] + Vector3(0, 1.2, 0) - eye
		var d := to.length()
		if d < 2.0 or (d < 30.0 and absf(angle_difference(c["yaw"], atan2(-to.x, -to.z))) < 0.5 and mm.map.clear_line(eye, eye + to, 0.5)):
			p["seen"] = mm.tick
			held.erase(p["id"])
			continue
		var who: String = held.get(p["id"], "")
		if who != "" and who != c["id"] and bool(mm.combatants.get(who, {}).get("alive", false)):
			continue
		if d < best_d:
			best_d = d
			best = p
	for i: int in held.keys():
		if held[i] == c["id"]:
			held.erase(i)
	if not best.is_empty():
		held[best["id"]] = c["id"]
	return best

## Where they would come from: the best covered post near the bomb that is not under this bot's own feet.
func _likely_corner(pos: Vector3) -> Vector3:
	var best := Vector3.INF
	var most := -INF
	for p: Dictionary in posts:
		var worth := float(p["walls"]) * 2.0 - absf(float(p["far"]) - 14.0) * 0.4
		if worth > most and _xz(p["pos"], pos) > 4.0:
			most = worth
			best = p["pos"]
	return best + Vector3(0, 1.3, 0) if best != Vector3.INF else best

## One of them defuses: the nearest bot, one with a kit from up to ten metres further off. A person who is on the bomb is left to it.
func _is_defuser(mm: Node, c: Dictionary, at: Vector3) -> bool:
	var mine := _xz(c["pos"], at) - (10.0 if c["has_defuse_kit"] else 0.0)
	for o: Dictionary in mm.combatants.values():
		if o["alive"] and o["team"] == c["team"] and o["id"] != c["id"] and o["is_bot"] \
				and _xz(o["pos"], at) - (10.0 if o["has_defuse_kit"] else 0.0) < mine - 0.5:
			return false
	return true

## Where the ways in to that site (or to both) come into view from up there: one point for each.
static func _in_view(mm: Node, feet: Vector3, key: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for site: String in [key] if key != "mid" else ["A", "B"]:
		for way: Array in mm.map.bot_plan.get("routes", {}).get(site, []):
			for id: Variant in way:
				var at := _wp(mm, id) + Vector3(0, 1.4, 0)
				if at != Vector3.INF and mm.map.clear_line(feet + Vector3(0, MoveSim.EYE_HEIGHT, 0), at, 0.4):
					out.append(at)
					break
	return out

func _hold(mm: Node, c: Dictionary, key: String, has_enemy: bool) -> void:
	var pos: Vector3 = c["pos"]
	# Lost sight of an attacker close by: push to where they were instead of waiting. A scoped rifle keeps the corner they went
	# behind in its sights a moment first
	if last_known != Vector3.INF and not has_enemy and last_known_t > 0.0:
		var d := _xz(last_known, pos)
		if d > 9.0 and last_known_t > 4.5 and not REACH.has(_gun(c)) and _knows(mm, "patience"):
			g_look = last_known + Vector3(0, 1.4, 0)
			return
		if d > 4.0 and d < 22.0:
			g_pos = last_known
			g_face = last_known + Vector3(0, 1.4, 0)
			return
	if last_known_t <= 0.0:
		last_known = Vector3.INF
	if not ledge.is_empty():
		g_pos = ledge["pos"]
		if not ledge.has("looks"):
			ledge = ledge.merged({"looks": _in_view(mm, ledge["pos"], key)})
		if not ledge["looks"].is_empty():
			g_look = ledge["looks"][(mm.tick / 200 + index) % ledge["looks"].size()]
		return
	var list: Array = mm.map.bot_plan.get("holds", {}).get(key, [])
	if list.is_empty():
		var fallback: String = {"A": "siteA", "B": "siteB", "mid": "mid"}[key]
		g_pos = mm.map.bot_holds.get(fallback, pos)
	else:
		_use_spot(mm.map, list[slot % list.size()])

## Attackers go where the bomb goes: a human carrier heading for the other site takes the bots with them, and a
## bot carrier whose team is being cut down on the way in turns round once.
func _follow_carrier(mm: Node, c: Dictionary) -> void:
	var carrier: Dictionary = mm.combatants.get(mm.bomb["carrier_id"], {})
	if carrier.is_empty():
		return
	var other := "B" if atk_site == "A" else "A"
	var here: float = carrier["pos"].distance_to(mm.map.site(atk_site).get("center", Vector3.ZERO))
	var there: float = carrier["pos"].distance_to(mm.map.site(other).get("center", Vector3.ZERO))
	var turn := false
	var ordered_site: bool = mm.team_orders.get("attack", {}).get("order", "") in ["go_a", "go_b"]
	if not carrier["is_bot"]:
		turn = there < here - 15.0
	elif not ordered_site and carrier["id"] == c["id"] and not atk_rotated and mm.phase_timer > 45.0 and here > 25.0:
		turn = mm.get_alive_counts()["attack"] <= atk_count - 2
	if turn:
		atk_site = other
		atk_rotated = true
		for id: String in mm.team_ids("attack"):
			var br: BotBrain = mm._priv[id]["brain"]
			if br != null:
				br._set_route(mm)

# ---------------------------------------------------------------------------------------------
# Getting there
# ---------------------------------------------------------------------------------------------

## The waypoint to start from: the nearest one the bot can actually walk straight to.
func _start_wp(map: MapData, pos: Vector3) -> int:
	var chest := pos + Vector3(0, 0.9, 0)
	var order: Array = []
	for i in map.wp_pos.size():
		var w := map.wp_pos[i]
		var dy := absf(w.y - pos.y)
		order.append([_xz(w, pos) + (dy * 2.5 if dy > 0.6 else 0.0), i])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in mini(5, order.size()):
		if map.clear_line(chest, map.wp_pos[order[k][1]] + Vector3(0, 0.9, 0), 0.2):
			return order[k][1]
	return order[0][1] if not order.is_empty() else -1

func _build_path(map: MapData, pos: Vector3, goal: Vector3, via: Array, avoid: Dictionary) -> void:
	path = PackedInt32Array()
	path_i = 0
	var cur := _start_wp(map, pos)
	if cur < 0:
		return
	var goal_wp := map.nearest_wp(goal)
	var stops: Array[int] = []
	# The authored way in, from the point of it nearest to where the bot stands (so a repath does not walk back)
	var first := 0
	var best := INF
	for k in via.size():
		var wi := map.wp_index(str(via[k]))
		if wi >= 0 and _xz(map.wp_pos[wi], pos) < best:
			best = _xz(map.wp_pos[wi], pos)
			first = k
	for k in range(first, via.size()):
		var wi := map.wp_index(str(via[k]))
		if wi >= 0:
			stops.append(wi)
	stops.append(goal_wp)
	path.append(cur)
	for s in stops:
		var leg := map.find_path(cur, s, avoid)
		for k in range(1, leg.size()):
			path.append(leg[k])
		cur = s
	# Skip the first waypoint when it lies behind the bot (and the second is not round a corner, or up a stair it stands under)
	if path.size() > 1 and _xz(map.wp_pos[path[1]], pos) < _xz(map.wp_pos[path[1]], map.wp_pos[path[0]]) \
			and (_open_way(map, pos, map.wp_pos[path[1]]) or _steps_up(map, pos, map.wp_pos[path[1]])):
		path_i = 1

## The point to walk at right now on the way to `goal`, or Vector3.INF once there.
func _nav(map: MapData, pos: Vector3, goal: Vector3, via: Array) -> Vector3:
	var d := _xz(goal, pos)
	if d < 0.7 and absf(goal.y - pos.y) < 1.6:
		return Vector3.INF
	if nav_goal == Vector3.INF or nav_goal.distance_to(goal) > 1.5:
		nav_goal = goal
		_build_path(map, pos, goal, via, {})
	while path_i < path.size():
		var w := map.wp_pos[path[path_i]]
		var off := _xz(w, pos)
		var next: Vector3 = map.wp_pos[path[path_i + 1]] if path_i + 1 < path.size() else goal
		# There is there when the way on is open from here: a corner is not cut into a door post, nor past the foot of a stair
		if absf(w.y - pos.y) < 1.8 and (off < 0.6 or (off < maxf(1.0, map.wp_radius[path[path_i]]) + 0.3 and absf(next.y - pos.y) < 0.5 and _open_way(map, pos, next))):
			path_i += 1
		# Flown past it: on, not back, if the next can be walked to from here
		elif off < 5.0 and (pos - w).dot(next - w) > 0.0 and absf(next.y - w.y) < 0.5 and absf(pos.y - w.y) < 3.0 and _open_way(map, pos, next) \
				and _footing(map, Vector3(pos.x, w.y, pos.z), ((next - pos) * Vector3(1, 0, 1)).normalized(), _xz(next, pos)):
			path_i += 1
		else:
			return w
	return goal

## Can a body walk straight from `a` to `b` on the level: nothing across its width between the height of a step and its head.
static func _open_way(map: MapData, a: Vector3, b: Vector3) -> bool:
	var r := MoveSim.PLAYER_RADIUS
	var d := (b - a).normalized()
	for h: float in [MoveSim.STEP_HEIGHT + 0.05 + r, MoveSim.PLAYER_HEIGHT - r]:
		if map.sweep_point(a.x, a.y + h, a.z, d.x, d.y, d.z, a.distance_to(b), r):
			return false
	return true

## The feet to `at`, whatever the eyes are on.
static func _step_to(inp: MoveInput, pos: Vector3, at: Vector3) -> void:
	var rel := angle_difference(inp.yaw, atan2(pos.x - at.x, pos.z - at.z))
	inp.forward = cos(rel)
	inp.right = -sin(rel)

## The nearest place a few steps away that will do: straight to walk to, on this floor. Vector3.INF if there is none.
func _step_away(map: MapData, pos: Vector3, will_do: Callable) -> Vector3:
	var first := rng.randi() % 8
	for far: float in [2.0, 3.5, 5.0]:
		for i in 8:
			var a := TAU * float(first + i) / 8.0
			var p := pos + Vector3(cos(a), 0.0, sin(a)) * far
			p.y = map.floor_below(p + Vector3(0, 0.5, 0))
			if absf(p.y - pos.y) < 0.4 and will_do.call(p) and _open_way(map, pos, p) and MoveSim.fits(map, p) and not _deadly(map, p):
				return p
	return Vector3.INF

## Somewhere close that a pair of eyes at `eye` cannot see into.
func _cover_from(map: MapData, pos: Vector3, eye: Vector3) -> Vector3:
	return _step_away(map, pos, func(p: Vector3) -> bool:
		return not map.clear_line(eye, p + Vector3(0, MoveSim.EYE_HEIGHT, 0), 0.3) and not map.clear_line(eye, p + Vector3(0, 0.6, 0), 0.3))

func _aim_at(inp: MoveInput, c: Dictionary, eye: Vector3, target: Vector3, speed: float, dt: float) -> float:
	var d := target - eye
	var want_yaw := atan2(-d.x, -d.z)
	var want_pitch := clampf(atan2(d.y, maxf(0.001, Vector2(d.x, d.z).length())), -1.2, 1.2)
	inp.yaw = lerp_angle(c["yaw"], want_yaw, minf(1.0, speed * dt))
	inp.pitch = lerpf(c["pitch"], want_pitch, minf(1.0, speed * dt))
	return maxf(absf(angle_difference(inp.yaw, want_yaw)), absf(want_pitch - inp.pitch))

## The direction with the longest clear view from here: where to look when nobody said where.
func _open_yaw(map: MapData, eye: Vector3, around: float) -> float:
	var best := around
	var best_d := -1.0
	for k in 12:
		var y := around + TAU * float(k) / 12.0
		var d := 60.0
		if map.raycast(eye, MoveSim.forward_dir(y, 0.0), 60.0):
			d = map.hit_dist
		# A little loyalty to the way it already faces, so it does not spin
		d -= absf(angle_difference(around, y)) * 2.0
		if d > best_d:
			best_d = d
			best = y
	return best

## Half a body's width and a little over.
const SHOULDER_M := 0.47

func _move_toward(inp: MoveInput, c: Dictionary, b: MoveBody, map: MapData, mt: Vector3, dt: float, sprint: bool) -> void:
	var pos: Vector3 = c["pos"]
	var want_yaw := atan2(-(mt.x - pos.x), -(mt.z - pos.z))
	inp.yaw = lerp_angle(c["yaw"], want_yaw, minf(1.0, 9.0 * dt))
	# The corner of something in the way of one shoulder only: round it on the other side (yaw grows to the left). The look
	# goes along the slope to where it is heading, so the steps of a stair are not in the way.
	var way := MoveSim.forward_dir(want_yaw, 0.0)
	var side := Vector3(-way.z, 0.0, way.x) * SHOULDER_M
	way = (way + Vector3(0, clampf((mt.y - pos.y) / maxf(1.0, _xz(mt, pos)), -1.0, 1.0), 0)).normalized()
	var knee := pos + Vector3(0, 0.6, 0)
	var left := map.raycast(knee - side, way, 1.1) and map.hit_dist > 0.01
	var right := map.raycast(knee + side, way, 1.1) and map.hit_dist > 0.01
	if left != right:
		want_yaw += -0.9 if left else 0.9
	elif left and mt.y < pos.y + 0.45 and map.raycast(pos + Vector3(0, 2.6, 0), MoveSim.forward_dir(want_yaw, 0.0), 1.5):
		# A wall across the way and too high to hop: along it, to the side the way leans to
		var n := map.hit_normal()
		var along := (mt - pos) * Vector3(1, 0, 1)
		along -= n * along.dot(n)
		if along.length() > 0.5:
			want_yaw = atan2(-along.x, -along.z)
	var flat := _xz(mt, pos)
	inp.pitch = lerpf(c["pitch"], clampf(atan2(mt.y - pos.y, maxf(2.0, flat)) * 0.6, -0.5, 0.5), minf(1.0, 5.0 * dt))
	# Keys relative to where it faces, so a slow turn does not walk it into the wall
	var rel := angle_difference(inp.yaw, want_yaw)
	inp.forward = cos(rel)
	inp.right = -sin(rel) + crowd_right
	inp.sprint = sprint and absf(rel) < 0.5

	# The corner to look into on the way: strafe past it with the eyes on it
	if g_face != Vector3.INF and _xz(g_face, pos) > 1.0 and (_xz(g_face, pos) < 14.0 or map.clear_line(pos + Vector3(0, MoveSim.EYE_HEIGHT, 0), g_face, 0.5)):
		var f := g_face - (pos + Vector3(0, MoveSim.EYE_HEIGHT, 0))
		inp.yaw = lerp_angle(c["yaw"], atan2(-f.x, -f.z), minf(1.0, 9.0 * dt))
		inp.pitch = lerpf(c["pitch"], clampf(atan2(f.y, maxf(1.0, Vector2(f.x, f.z).length())), -1.0, 1.0), minf(1.0, 8.0 * dt))
		rel = angle_difference(inp.yaw, want_yaw)
		inp.forward = cos(rel)
		inp.right = -sin(rel) + crowd_right
		# The last step before it comes into view is made with the sights already up
		var next := pos + Vector3(mt.x - pos.x, 0.0, mt.z - pos.z).limit_length(1.8)
		inp.ads = (alert > 0.0 or trade_t > 0.0 or last_known_t > 0.0) and _xz(g_face, pos) < 32.0 and map.clear_line(next + Vector3(0, MoveSim.EYE_HEIGHT, 0), g_face, 0.5)
		inp.sprint = sprint and absf(rel) < 0.5 and not inp.ads
	# Pre-aim nearby known or heard threat while rounding a corner instead of staring at the floor
	var pre_threat := Vector3.INF
	if last_known != Vector3.INF and last_known_t > 0.0 and _xz(last_known, pos) < 22.0:
		pre_threat = last_known
	elif heard != Vector3.INF and heard_t > 0.0 and _xz(heard, pos) < 20.0:
		pre_threat = heard
	if pre_threat != Vector3.INF and _xz(mt, pos) < 5.5 and map.clear_line(pos + Vector3(0, 1.4, 0), pre_threat + Vector3(0, 1.2, 0), 0.3):
		var tyaw := atan2(-(pre_threat.x - pos.x), -(pre_threat.z - pos.z))
		inp.yaw = lerp_angle(c["yaw"], tyaw, minf(1.0, 7.0 * dt))
		rel = angle_difference(inp.yaw, want_yaw)
		inp.forward = cos(rel)
		inp.right = -sin(rel) + crowd_right

	# Something knee-high or more in the way, or the next point is up a ledge: thruster. A stair is walked: a hop at the
	# foot of one carries past it.
	var dir := Vector3(-sin(want_yaw), 0.0, -cos(want_yaw))
	var up: bool = mt.y > pos.y + 0.45 and _xz(mt, pos) < 10.0 and b.on_ground()
	var stair := up and _steps_up(map, pos, mt)
	var high_target := up and not stair
	if high_target and _xz(mt, pos) < 7.0 and b.boost < clampf((mt.y - pos.y - 1.8) * 40.0, 15.0, 90.0):
		inp.forward = 0.0 # not enough in the tank to get up there: a moment on the ground fills it
		inp.right = 0.0
		jump_was = false
		return
	var blocked := not stair and map.raycast(pos + Vector3(0, 0.78, 0), dir, 1.05)
	if b.on_ground():
		if not blocked and not high_target and unstick_t <= 0.0:
			boosting_climb = false
			climb_boost_t = 0.0
		if blocked or high_target or unstick_t > 0.0:
			inp.jump = true
			inp.jump_pressed = not jump_was
			if blocked or high_target:
				boosting_climb = true
				climb_boost_t = 0.0
	elif (boosting_climb and mt.y > pos.y + 0.15 and b.boost > 4.0 and climb_boost_t < 1.15) \
			or (mt.y > pos.y + 0.35 and b.boost > 10.0 and climb_boost_t < 1.15):
		climb_boost_t += dt
		if b.thrust_cut:
			# One released step clears thrust_cut so the next step fires the exo thruster.
			inp.jump = false
			inp.jump_pressed = false
		else:
			inp.jump = true
			inp.jump_pressed = not jump_was
	else:
		boosting_climb = false
		climb_boost_t = 0.0
	jump_was = inp.jump

## Is it steps all the way up to `to`: nothing across the way, and the ground gets there without a rise too high to walk up.
static func _steps_up(map: MapData, from: Vector3, to: Vector3) -> bool:
	if not map.clear_line(from + Vector3(0, 0.6, 0), to + Vector3(0, 0.6, 0), 0.3):
		return false
	var n := ceili(_xz(from, to) / 0.3)
	var y := from.y
	for i in range(1, n + 1):
		var p := from.lerp(to, float(i) / n)
		y = map.floor_below(Vector3(p.x, y + MoveSim.STEP_HEIGHT, p.z))
	return absf(y - to.y) < 0.3

## Can a body go `far` metres that way through the air and come down on something? Nothing in the way at chest height, and
## ground: no trick of a bot's ends in a hole, in the river or off the map.
static func _clear_run(map: MapData, feet: Vector3, dir: Vector3, far: float) -> bool:
	return not map.raycast(feet + Vector3(0, 1.0, 0), dir, far) and _footing(map, feet, dir, far)

## The same for a hop on the thrusters: nothing over the way either that it would end on top of.
static func _clear_hop(map: MapData, feet: Vector3, dir: Vector3) -> bool:
	var high := feet + Vector3(0, 2.4, 0)
	return _clear_run(map, feet, dir, WALL_JUMP_M) and _open_way(map, high, high + dir * WALL_JUMP_M)

## Ground all along, no more than a step down.
static func _footing(map: MapData, feet: Vector3, dir: Vector3, far: float) -> bool:
	var d := 1.0
	while d < far + 1.0:
		var p := feet + dir * d
		var y := map.floor_below(p + Vector3(0, 1.0, 0))
		if y < feet.y - 1.3 or _deadly(map, Vector3(p.x, y, p.z)):
			return false
		d += 1.0
	return true

## How far the way goes on in that direction without a turn, by the points of it still ahead: they may lie `wide` metres to the
## side. Whoever takes off just before a corner flies past it and has to walk back.
func _straight(map: MapData, pos: Vector3, mt: Vector3, dir: Vector3, wide: float) -> float:
	var far := 0.0
	for i in range(path_i, maxi(path_i + 1, path.size())):
		var to := ((mt if i == path_i else map.wp_pos[path[i]]) - pos) * Vector3(1, 0, 1)
		var along := to.dot(dir)
		if along < far or (to - dir * along).length() > wide + 0.1 * along:
			break
		far = along
	return far

## Ground that kills (maps with a chasm mark it).
static func _deadly(map: MapData, feet: Vector3) -> bool:
	return map.has_method("in_kill_zone") and bool(map.call("in_kill_zone", feet))

## The second press and the burn after it, for as long as the trick lasts: the key has to come up once before it lights.
func _thrust(inp: MoveInput, b: MoveBody) -> void:
	inp.jump = not b.thrust_cut
	inp.jump_pressed = inp.jump and not jump_was
	jump_was = inp.jump

## Movement a person would show off with on a long open leg: a wall-run along a wall beside the way and the jump off it, a
## sprint slide into a boost hop, and a slide into cover when there is somebody about. One at a time, with a rest between.
func _tricks(mm: Node, inp: MoveInput, c: Dictionary, b: MoveBody, map: MapData, mt: Vector3, dt: float) -> void:
	trick_cd -= dt
	var pos: Vector3 = c["pos"]
	var chest := pos + Vector3(0, 1.0, 0)
	var right := Vector3(cos(inp.yaw), 0.0, -sin(inp.yaw))
	var going := Vector3(b.vx, 0.0, b.vz).normalized()
	var room := _straight(map, pos, mt, going, 3.0 if trick == "wallrun" else 1.5)
	var somebody := alert > 0.0 or heard_t > 0.0 or last_known_t > 0.0
	if trick == "wall_approach":
		# Drift over to the wall at a sprint, jump when the shoulder is nearly on it
		trick_t -= dt
		inp.forward = 1.0
		inp.sprint = true
		inp.right = trick_side * 0.7
		if map.raycast(chest, right * trick_side, 1.0) and map.runnable[map.hit_box] == 1:
			inp.jump = true
			inp.jump_pressed = true
			trick = "wallrun"
			trick_t = 1.7
		elif trick_t <= 0.0:
			trick = ""
		return
	if trick == "wallrun":
		# No thruster while on the wall: lean in, run, and jump at the end of it, where the launch carries furthest, or where
		# there is just room left for it before the next turn. Only on to ground that is there: otherwise let go and drop
		trick_t -= dt
		inp.forward = 1.0
		inp.sprint = true
		inp.right = trick_side * (0.3 if b.wallrunning() else 0.7)
		inp.jump = false
		inp.jump_pressed = false
		if b.wallrunning():
			var ground := Vector3(pos.x, map.floor_below(pos + Vector3(0, 0.1, 0)), pos.z)
			var ends := trick_t < 0.45 or not map.raycast(chest + going * 1.3, right * trick_side, 1.6)
			var launch := (going * (MoveSim.WALLRUN_SPEED + MoveSim.WALLRUN_KICK_FORWARD) + Vector3(b.wnx, 0, b.wnz) * MoveSim.WALLRUN_KICK_OUT).normalized()
			if not _footing(map, ground, going, DROP_M):
				trick = "" # nothing to come down on much longer: off the wall now
				inp.forward = -1.0
				inp.right = -trick_side
			elif (ends or room < WALL_JUMP_M + 1.0) and room > WALL_JUMP_M - 2.0 and _clear_run(map, ground, launch, WALL_JUMP_M):
				trick = ""
				inp.jump = true
				inp.jump_pressed = true
				jump_was = true # (no thruster after it: that lifts, and takes the speed of the launch away)
			elif ends or room < 2.5:
				trick = ""
				inp.forward = 0.0
		elif trick_t <= 0.0 or (b.on_ground() and trick_t < 1.3):
			trick = ""
		return
	if trick == "slide" or trick == "slide_in":
		trick_t -= dt
		inp.crouch = true
		if trick == "slide" and somebody and mm.config["bot_difficulty"] != "easy" and 0.55 - trick_t >= 0.22 and b.boost >= 25.0 \
				and room > WALL_JUMP_M and _clear_hop(map, pos, going):
			# Slide-jump chain into an exo boost hop.
			inp.crouch = false
			inp.jump = true
			inp.jump_pressed = true
			jump_was = true
			trick = "boost_hop"
			trick_t = 0.34
		elif trick_t <= 0.0:
			trick = ""
		return
	if trick == "boost_hop":
		trick_t -= dt
		inp.forward = 1.0
		inp.sprint = true
		if b.on_ground() and trick_t < 0.22:
			trick = ""
			jump_was = false
		elif trick_t <= 0.0 or b.boost <= 10.0:
			trick = ""
		else:
			_thrust(inp, b)
		return
	if trick_cd > 0.0 or not inp.sprint or not b.on_ground() or b.speed_xz() < 6.0:
		return
	var ahead := MoveSim.forward_dir(inp.yaw, 0.0)
	# The last steps to a corner with somebody about: slide into it, low and quick
	var left := _xz(g_pos, pos) if g_pos != Vector3.INF else INF
	if left > 4.0 and left < 6.5 and b.boost >= 20.0 and somebody and _knows(mm, "slide") \
			and absf(g_pos.y - pos.y) < 0.5 and _clear_run(map, pos, (g_pos - pos).normalized(), left - 0.8):
		trick = "slide_in"
		trick_t = 0.6
		trick_cd = 2.0
		inp.crouch = true
		inp.crouch_pressed = true
		return
	if room < 5.5 or absf(mt.y - pos.y) > 1.8:
		return
	trick_cd = 0.25
	if not _clear_run(map, pos, ahead, 4.8) or not _cool(mm, c, pos, ahead, WALL_JUMP_M):
		return
	var far := room > WALL_JUMP_M and _clear_run(map, pos, ahead, WALL_JUMP_M) # room for a long jump, not only for a slide
	for side: float in [1.0, -1.0]:
		if map.raycast(chest, right * side, 3.2) and map.hit_box >= 0 and map.runnable[map.hit_box] == 1 and rng.randf() < 0.7:
			# The wall has to go on for the length of the run, not end at a doorway, and the ground under it too
			var along := chest + ahead * 5.0
			if room < 11.0 or not map.raycast(along, right * side, 3.6) or map.runnable[map.hit_box] == 0 or not far:
				continue
			trick = "wall_approach"
			trick_side = side
			trick_t = 0.9
			trick_cd = 3.0 + rng.randf() * 2.0
			return
	var diff: String = str(mm.config["bot_difficulty"])
	var exo_chance: float = {"easy": 0.14, "medium": 0.58, "hard": 0.72, "elite": 0.85}.get(diff, 0.25)
	if b.boost >= 25.0 and rng.randf() < exo_chance:
		# (a hop is hard to hit but no quicker, a slide is both)
		if diff != "easy" and rng.randf() < (0.55 if somebody else 0.2) and far and _clear_hop(map, pos, ahead):
			trick = "boost_hop"
			trick_t = 0.34
			trick_cd = 1.4 + rng.randf() * 1.4
			inp.jump = true
			inp.jump_pressed = true
			jump_was = true
		else:
			trick = "slide"
			trick_t = 0.55
			trick_cd = (3.0 + rng.randf() * 2.0) if diff == "easy" else (1.4 + rng.randf() * 1.4)
			inp.crouch = true
			inp.crouch_pressed = true

## How far a jump off a wall or a boosted hop carries a bot, and how far it still goes when it lets go of the wall: it needs this
## much ground ahead.
const WALL_JUMP_M := 8.5
const DROP_M := 7.0

## Over the top: somebody went behind something this one could see over from two metres higher up. A jump, a burst of thrust,
## sights on the spot, and the shot from up there: with the sights up it goes where it is aimed, in the air too.
func _peek_over(mm: Node, inp: MoveInput, c: Dictionary, b: MoveBody, map: MapData, eye: Vector3, dt: float) -> bool:
	peek_cd -= dt
	if trick != "peek":
		if peek_cd > 0.0 or last_known == Vector3.INF or last_known_t < 2.0 or last_known_t > 6.0 or not b.on_ground() \
				or b.boost < 45.0 or c["reloading"] or int(c["ammo"]) == 0 or c["active_slot"] == "melee":
			return false
		peek_cd = 0.6
		var at := last_known + Vector3(0, 1.2, 0)
		var far := at.distance_to(eye)
		if not _knows(mm, "peek") or far < 7.0 or far > minf(45.0, float(REACH.get(_gun(c), 45.0)) * 1.4) or map.clear_line(eye, at, 0.4) \
				or not map.clear_line(eye + Vector3(0, 1.9, 0), at, 0.4) or map.raycast(eye, Vector3.UP, 2.6):
			return false
		trick = "peek"
		trick_t = 0.5
		peek_cd = 5.0
		inp.jump = true
		inp.jump_pressed = true
		jump_was = true
	elif b.on_ground() and trick_t < 0.3:
		trick = ""
		return false
	else:
		trick_t -= dt
		if trick_t > 0.0:
			_thrust(inp, b)
	_aim_at(inp, c, eye, last_known + Vector3(0, 1.2, 0), 10.0, dt)
	inp.ads = true
	return true

## Out of the fight for a moment, behind a corner: a flash of their own side about to go off is not looked at, the gun is made
## ready there, and then back out to where the last shot came from with the sights already up. Badly hurt it stays, and lets
## them come. True while it has the feet.
func _corner(mm: Node, inp: MoveInput, c: Dictionary, b: MoveBody, eye: Vector3) -> bool:
	var pos: Vector3 = c["pos"]
	var bang := _own_flash(mm, c, eye)
	if bang != Vector3.INF:
		inp.yaw = lerp_angle(c["yaw"], atan2(bang.x - pos.x, bang.z - pos.z), 0.6) # (away from it)
		return true
	var at := last_known + Vector3(0, 1.4, 0) if last_known != Vector3.INF else Vector3.INF
	if swing_t > 0.0 and at != Vector3.INF:
		_aim_at(inp, c, eye, at, 8.0, 1.0 / 30.0)
		return true
	if duck == Vector3.INF or at == Vector3.INF or not b.on_ground():
		return false
	_aim_at(inp, c, eye, at, 8.0, 1.0 / 30.0)
	var ready: bool = not c["reloading"] and int(c["ammo"]) > 0 and shot_t <= 0.15 and int(c["hp"]) > 35
	var to := duck_from if ready else duck
	inp.ads = ready
	if _xz(to, pos) > 0.5:
		_step_to(inp, pos, to)
	elif ready:
		duck = Vector3.INF # out, and nobody there
	return true

## A flash of this bot's own side in sight and about to go off, or Vector3.INF. Only for one that thinks of turning away.
func _own_flash(mm: Node, c: Dictionary, eye: Vector3) -> Vector3:
	for g: Dictionary in mm.grenades:
		if g["type"] == "flash" and float(g["remaining"]) < 0.45 and (g["owner"] == c["id"] or not mm.are_enemies(g["owner"], c["id"])) \
				and g["pos"].distance_to(eye) < 16.0 and (_knows(mm, "turn away") or (g["owner"] == c["id"] and _knows(mm, "wait"))) and mm.map.clear_line(eye, g["pos"], 0.3):
			return g["pos"]
	return Vector3.INF

## Is there fire at those feet, or in a moment: from where the bottle broke it creeps out for the first half second, and it runs
## through all of a patch of dry growth. Whoever knows that does not wait at the edge of it.
func _hot(mm: Node, feet: Vector3) -> bool:
	if mm.in_fire(feet) or not _knows(mm, "creep"):
		return mm.in_fire(feet)
	var patch: int = mm.map.burn_zone_at(feet)
	return mm.fires.values().any(func(f: Dictionary) -> bool:
		return not f["cells"].is_empty() and (f["remaining"] > WeaponDB.MOLLY["burn_time"] - 0.65 and f["cells"][0].distance_to(feet) < 3.4 \
			or patch >= 0 and Array(f["cells"]).any(func(cell: Vector3) -> bool: return mm.map.burn_zone_at(cell) == patch)))

## Would fire at those feet burn this one? A team-mate's does nothing (unless the match says so), but as long as one of its own or of
## the enemy's burns anywhere every fire does: the match asks only whether the feet are in one.
func _burns(mm: Node, c: Dictionary, feet: Vector3) -> bool:
	return not mm.fires.is_empty() and _hot(mm, feet) and mm.grenades.any(func(g: Dictionary) -> bool:
		return g["type"] == "molly" and g["active"] \
			and (g["owner"] == c["id"] or mm.config["friendly_fire"] or not mm.combatants.has(g["owner"]) or mm.are_enemies(g["owner"], c["id"])))

## Nothing on fire along the way, for so many metres.
func _cool(mm: Node, c: Dictionary, pos: Vector3, dir: Vector3, far: float) -> bool:
	return mm.fires.is_empty() or not range(1, ceili(far / 1.5) + 1).any(func(i: int) -> bool: return _burns(mm, c, pos + dir * (i * 1.5)))

func _check_stuck(c: Dictionary, map: MapData, mt: Vector3, dt: float) -> void:
	unstick_t -= dt
	stuck_t -= dt
	if stuck_t > 0.0:
		return
	stuck_t = 1.0
	var pos: Vector3 = c["pos"]
	# Not half a metre nearer in a second: hopping against a wall or going round and round under a stair is not getting on
	if mt == stuck_to and pos.distance_to(mt) > stuck_ref.distance_to(mt) - 0.5:
		stuck_n += 1
		# First a hop, then a sidestep, then another way round
		unstick_t = 0.5
		unstick_side = -unstick_side if stuck_n % 2 == 0 else unstick_side
		if stuck_n >= 3 and path_i < path.size():
			var avoid := {path[path_i]: 40.0}
			_build_path(map, pos, nav_goal, [], avoid)
		if stuck_n >= 6:
			nav_goal = Vector3.INF
			stuck_n = 0
	else:
		stuck_n = 0
	stuck_ref = pos
	stuck_to = mt

# ---------------------------------------------------------------------------------------------
# The tick
# ---------------------------------------------------------------------------------------------

## The slot to have out: the rifle while it has rounds, then the sidearm, then the knife. With someone close and the
## rifle's magazine empty the sidearm comes out at once: it is quicker than the reload.
static func _slot_to_hold(mm: Node, c: Dictionary, close: bool) -> String:
	var rifle: Array = mm.rounds(c, "primary") if c["primary_weapon"] != "" else [0, 0]
	var pocket: Array = mm.rounds(c, "secondary") if c["secondary_weapon"] != "" else [0, 0]
	if rifle[0] + rifle[1] > 0 and not (close and rifle[0] == 0 and pocket[0] > 0):
		return "primary"
	return "secondary" if pocket[0] + pocket[1] > 0 else "melee"

## The keys for this step. Whatever the bot decided, the view turns no faster than a hand can turn it.
func compute(mm: Node, c: Dictionary, b: MoveBody, dt: float, frozen: bool) -> MoveInput:
	var inp := _think(mm, c, b, dt, frozen)
	var most: float = float(SKILL.get(mm.config["bot_difficulty"], SKILL["easy"])["turn"]) * dt
	inp.yaw = c["yaw"] + clampf(angle_difference(c["yaw"], inp.yaw), -most, most)
	inp.pitch = c["pitch"] + clampf(inp.pitch - c["pitch"], -most, most)
	# Whatever the step is for, not into fire: it waits at the edge, which is not being stuck, and a step back from it: the next
	# one in the queue pushes
	if not mm.fires.is_empty() and b.on_ground() and not _burns(mm, c, c["pos"]):
		var step := (MoveSim.forward_dir(inp.yaw, 0.0) * inp.forward + Vector3(cos(inp.yaw), 0.0, -sin(inp.yaw)) * inp.right).limit_length(1.0)
		if mm.map.raycast(c["pos"] + Vector3(0, 0.9, 0), step.normalized(), 1.7): # (into a wall is along it)
			step -= mm.map.hit_normal() * step.dot(mm.map.hit_normal())
		var close := _burns(mm, c, c["pos"] + step * 0.8)
		if close or _burns(mm, c, c["pos"] + step * 1.7):
			inp.forward *= -1.0 if close else 0.0
			inp.right *= -1.0 if close else 0.0
			inp.sprint = false
			stuck_ref = Vector3.INF
	return inp

func _think(mm: Node, c: Dictionary, b: MoveBody, dt: float, frozen: bool) -> MoveInput:
	var inp := MoveInput.new()
	inp.yaw = c["yaw"]
	inp.pitch = c["pitch"]
	if frozen:
		last_known = Vector3.INF
		inp.select_slot = _slot_to_hold(mm, c, false)
		return inp
	var skill: Dictionary = SKILL.get(mm.config["bot_difficulty"], SKILL["easy"])
	var map: MapData = mm.map
	var pos: Vector3 = c["pos"]
	var eye := pos + Vector3(0, MoveSim.eye_height(b), 0)
	# Earned streaks go off right away
	if not c["streaks"].is_empty():
		inp.use_streak = c["streaks"][0]

	var close: bool = enemy_id != "" and enemy_dist < POCKET_M or c["active_slot"] == "secondary" and calm_t < 1.5
	var swap_finish: bool = enemy_id != "" and enemy_dist < 9.5 and shot_t > 0.55 and str(c["primary_weapon"]) in ["harrier", "peregrine"] and int(mm.rounds(c, "secondary")[0]) > 0
	inp.select_slot = "secondary" if swap_finish else _slot_to_hold(mm, c, close)
	if c["active_slot"] == inp.select_slot and int(c["ammo"]) == 0 and not c["reloading"]:
		inp.reload = true
	var wid: String = mm.get_active_weapon(c)
	var spec: Dictionary = WeaponDB.get_spec(wid)
	var gun: bool = spec["slot"] != "melee"

	# Near the edge of the safe area: in, and well in, before going back to the plan
	if not mm.in_safe_zone(pos, 4.0):
		zone_run = true
	elif mm.in_safe_zone(pos, float(mm.safe_zone["radius"]) * 0.5):
		zone_run = false
	# 1. Who is in view
	var blind: bool = c["flash_blind"] > 0.45
	duck_cd -= dt
	duck_t -= dt
	if duck_t <= 0.0:
		duck = Vector3.INF
	swing_t -= dt
	evade_cd = maxf(0.0, evade_cd - dt)
	var took_hit: bool = c["hp"] < last_hp
	if took_hit:
		alert = 3.0
		# Being hit throws the aim off and costs a moment
		_roll_aim(skill, 0.0, 0.0, 2.0)
		shot_t = maxf(shot_t, 0.3)
	last_hp = c["hp"]
	alert -= dt
	heard_t -= dt
	scan_t -= dt
	if scan_t <= 0.0:
		scan_t = SCAN_EVERY
		_scan(mm, c, eye, skill)
	var enemy: Dictionary = mm.combatants.get(enemy_id, {}) if not blind else {}
	if not enemy.is_empty() and not enemy["alive"]:
		enemy = {}
		enemy_id = ""
	var has_enemy := not enemy.is_empty()

	# 2. What the round asks of it
	_decide(mm, c, dt, has_enemy)
	if g_interact:
		inp.interact = true
		inp.crouch = true
		return inp

	if not has_enemy:
		combat_exo = ""
		combat_exo_t = 0.0
		last_enemy_id = ""
		has_last_dir = false
		calm_t += dt
	elif last_enemy_id != enemy_id:
		last_enemy_id = enemy_id
		has_last_dir = false
		reaction_t = float(skill["reaction"]) * rng.randf_range(0.8, 1.25)
		# Expected, right there: whoever has the sights on the corner is quicker than whoever walks round it
		var there := last_known if last_known_t > 0.0 else (heard if heard_t > 0.0 else Vector3.INF)
		if (c["ads_progress"] >= WeaponDB.SCOPE_IN or (there != Vector3.INF and _xz(there, enemy["pos"]) < 5.0)) \
				and absf(angle_difference(c["yaw"], atan2(pos.x - enemy["pos"].x, pos.z - enemy["pos"].z))) < 0.3 and _knows(mm, "ready"):
			reaction_t *= 0.6
		var e_vel: Vector3 = enemy["vel"]
		_roll_aim(skill, Vector2(e_vel.x, e_vel.z).length(), (enemy["pos"] - pos).length())
		# The swing onto a new target carries past it
		var e_to: Vector3 = enemy["pos"] - pos
		over_yaw = angle_difference(c["yaw"], atan2(-e_to.x, -e_to.z)) * float(skill["overshoot"])
		over_pitch = 0.0
	reaction_t = maxf(0.0, reaction_t - dt)
	# Below zero the shot timer counts how long a shot has been waiting to be lined up
	var fighting := has_enemy and reaction_t <= 0.0
	shot_t = shot_t - dt if fighting else maxf(0.0, shot_t - dt)

	# 3. A fight. Until the reaction time is up the bot carries on with what it was doing. (And what is already leaving the hand
	# goes where it was meant to: half way through a throw a swing of the view would drop it at its own feet.)
	if fighting and nade_type != "" and nade_gone:
		_line_up(mm, inp, c, b, eye, dt)
		return inp
	if fighting:
		calm_t = 0.0
		nade_type = ""
		trick = ""
		swing_t = 0.0
		last_known = enemy["pos"]
		last_known_t = 7.0
		var dist: float = (enemy["pos"] - pos).length()
		# Head or upper chest
		var aim_h := MoveSim.eye_for(enemy["crouching"], enemy["move_state"] == "sliding") - (0.0 if aim_head else 0.35)
		# A rifle bullet takes time: the better bots aim where the target will be (hard roughly, elite well)
		var at: Vector3 = enemy["pos"]
		var bullet_speed: float = spec.get("muzzle_speed", 0.0)
		var lead: float = lead_override if lead_override >= 0.0 else float(skill.get("lead", 0.0))
		if bullet_speed > 0.0 and lead > 0.0:
			at += (enemy["vel"] as Vector3) * (dist / bullet_speed) * lead
		var dx: float = at.x - pos.x
		var dz: float = at.z - pos.z
		var dy: float = at.y + aim_h + WeaponDB.bullet_drop(wid, dist) * lead - eye.y # (and allow for its fall as well as they lead)
		var dir_yaw := atan2(-dx, -dz)
		var dir_pitch := atan2(dy, maxf(0.001, Vector2(dx, dz).length()))
		# Follow the target as it drifts across the view, then close the rest of the gap to this shot's aim point
		var drift_yaw: float = angle_difference(last_dir_yaw, dir_yaw) * float(skill["tracking"]) if has_last_dir else 0.0
		var drift_pitch: float = (dir_pitch - last_dir_pitch) * float(skill["tracking"]) if has_last_dir else 0.0
		has_last_dir = true
		last_dir_yaw = dir_yaw
		last_dir_pitch = dir_pitch
		over_yaw *= exp(-dt * 5.0)
		var want_yaw := dir_yaw + aim_yaw + over_yaw
		var want_pitch := clampf(dir_pitch + aim_pitch, -1.2, 1.2)
		var k := minf(1.0, float(skill["aim_speed"]) * dt)
		inp.yaw = lerp_angle(c["yaw"] + drift_yaw, want_yaw, k)
		inp.pitch = lerpf(c["pitch"] + drift_pitch, want_pitch, k)

		# Like a player with a bolt gun: sidestep while the next round chambers, stand to line up the shot. The better ones never stand
		strafe_t -= dt
		if strafe_t <= 0.0:
			strafe_dir = -strafe_dir
			strafe_t = 0.45 + rng.randf() * 0.7
			if g_look != Vector3.INF and g_pos != Vector3.INF and _xz(g_pos, pos) > 1.0 and _xz(g_pos, pos) < 6.0:
				# Holding a place: to and fro about it, not further and further out of it
				strafe_dir = signf((g_pos - pos).dot(Vector3(cos(c["yaw"]), 0.0, -sin(c["yaw"]))) + 0.001)
		if shot_t > 0.0 or c["reloading"] or _knows(mm, "strafe"):
			inp.right = strafe_dir * 0.8
		var reach: float = REACH.get(wid, INF)
		var hurt: bool = int(c["hp"]) <= 35
		# Not there to be shot at while the bolt works or the magazine is changed: behind the nearest corner, then out again
		if duck_cd <= 0.0 and duck == Vector3.INF and gun and not zone_run and b.on_ground() and combat_exo == "" and not c["has_bomb"] \
				and (c["reloading"] or shot_t > DUCK_SEC) and dist > 7.0 and _knows(mm, "duck"):
			duck_cd = 0.7
			duck = _cover_from(map, pos, enemy["pos"] + Vector3(0, 1.45, 0))
			duck_from = pos
			duck_t = 2.6 if hurt else 1.8
		if duck != Vector3.INF and (c["reloading"] or shot_t > 0.12 or hurt):
			_step_to(inp, pos, duck)
			inp.sprint = true
		elif hurt or (c["reloading"] and int(c["hp"]) < 95):
			inp.forward = -0.85
			if hurt and c["smokes"] > 0 and nade_cd <= 0.0:
				inp.throw_grenade = "smoke"
				nade_cd = NADE_EVERY_SEC
		elif not gun:
			inp.forward = 1.0 # a knife has to get there
			inp.sprint = dist > 4.0
		elif dist > reach:
			inp.forward = 1.0 # a gun for close quarters: nearer, at a run whenever it is not about to fire
			inp.sprint = shot_t > 0.25
		elif reach == INF and dist < 9.0 and REACH.has(_gun(enemy)):
			inp.forward = -0.6 # away from a gun for close quarters
		elif reach == INF and dist > 22.0 and not g_quiet and not _knows(mm, "patience"):
			inp.forward = 0.45
		elif dist < 6.0:
			inp.forward = -0.45
		inp.crouch = g_crouch and g_pos != Vector3.INF and _xz(g_pos, pos) < 1.0
		if _burns(mm, c, pos):
			_step_to(inp, pos, _out_of_fire(mm, pos))
		elif zone_run:
			# Fighting at the edge of the safe area: the feet go inwards whatever the hands do
			var inside := _nav(map, pos, _nearest_inside(mm, pos), [])
			_step_to(inp, pos, inside if inside != Vector3.INF else mm.safe_zone["center"])

		# Sights up, then fire once the crosshair has settled on its aim point
		inp.ads = gun and not (inp.sprint and shot_t > 0.25)
		var off := maxf(absf(angle_difference(inp.yaw, want_yaw)), absf(want_pitch - inp.pitch))
		var settled := off < atan2(0.2, dist)
		var close_enough := shot_t < -PATIENCE_SEC and off < atan2(1.5, dist)
		scope_t = scope_t + dt if c["ads_progress"] >= WeaponDB.SCOPE_IN else 0.0
		var sights_up: bool = not gun or scope_t >= float(skill["scope_hold"]) or (c["reload_stage"] != "" and int(c["ammo"]) > 0 and dist < HIP_M)
		# Only at someone it can see right now: never through smoke, never at where they were
		var ready: bool = combat_exo == "" and sights_up and dist < float(spec["range_m"]) and shot_t <= 0.0 and (settled or close_enough) and absf(over_yaw) < atan2(0.6, dist) and _sees(mm, eye, enemy)
		# A rail pistol at a distance: the trigger stays down until its coils are full and the shot is lined up
		var rail: bool = spec.has("charged") and int(c["ammo"]) >= int(spec["charged"]["cells"]) and dist > RAIL_FROM_M
		if rail and not (ready and float(c["charge"]) >= 1.0):
			inp.fire = true
			inp.fire_pressed = float(c["charge"]) <= 0.0
		elif ready:
			inp.fire = not rail # (letting go is the shot)
			inp.fire_pressed = not rail
			shot_t = float(spec["cycle_time"]) + float(skill["shot_delay"]) * rng.randf_range(0.6, 1.4)
			var ev: Vector3 = enemy["vel"]
			_roll_aim(skill, Vector2(ev.x, ev.z).length(), dist) # the next shot gets its own error
		if combat_exo != "" and not took_hit and shot_t <= 0.05 and b.on_ground():
			combat_exo = ""
		var diff_c: String = str(mm.config["bot_difficulty"])
		var exo_p: float = {"easy": 0.12, "medium": 0.55, "hard": 0.75, "elite": 0.85}.get(diff_c, 0.35)
		var wants_exo: bool = took_hit or (gun and shot_t > 0.70 and dist < 28.0 and not c["reloading"]) or (bool(c["reloading"]) and int(c["hp"]) < 95 and dist < 34.0)
		if combat_exo == "" and wants_exo and evade_cd <= 0.0 and b.boost >= 25.0 and b.on_ground() and float(c["planting"]) <= 0.0 and float(c["defusing"]) <= 0.0 and (took_hit or rng.randf() < exo_p):
			evade_cd = 4.5 if diff_c == "easy" else 2.0
			strafe_dir = -strafe_dir
			var aside := Vector3(cos(inp.yaw), 0.0, -sin(inp.yaw))
			if not _clear_run(map, pos, aside * strafe_dir, 3.5) or not _cool(mm, c, pos, aside * strafe_dir, 3.5):
				strafe_dir = -strafe_dir
			if not _clear_run(map, pos, aside * strafe_dir, 3.5) or not _cool(mm, c, pos, aside * strafe_dir, 3.5):
				pass # no room on either side
			elif rng.randf() < 0.55:
				combat_exo = "boost_strafe"
				combat_exo_t = 0.30
				inp.right = strafe_dir
				inp.sprint = true
				inp.jump = true
				inp.jump_pressed = true
				jump_was = true
			else:
				combat_exo = "slide_boost"
				combat_exo_t = 0.38
				inp.right = strafe_dir
				inp.sprint = true
				inp.crouch = true
				inp.crouch_pressed = true
		elif combat_exo == "slide_boost":
			combat_exo_t -= dt
			inp.right = strafe_dir
			inp.sprint = true
			if combat_exo_t > 0.20:
				inp.crouch = true
			elif b.boost <= 10.0 or combat_exo_t <= 0.0:
				combat_exo = ""
			elif b.on_ground():
				inp.crouch = false
				inp.jump = true
				inp.jump_pressed = true
				jump_was = true
			else:
				_thrust(inp, b)
		elif combat_exo == "boost_strafe":
			combat_exo_t -= dt
			inp.right = strafe_dir
			inp.sprint = true
			if b.on_ground() and combat_exo_t < 0.20:
				combat_exo = ""
				jump_was = false
			elif combat_exo_t <= 0.0 or b.boost <= 10.0:
				combat_exo = ""
			else:
				_thrust(inp, b)
		# Hurt: a smoke to get out of it. (A flash is thrown from behind the corner, not into its own eyes: _think_grenade)
		if dist > 12.0 and dist < 30.0 and nade_cd <= 0.0 and int(c["hp"]) < 50 and c["smokes"] > 0 and rng.randf() < 0.03:
			inp.throw_grenade = "smoke"
			nade_cd = NADE_EVERY_SEC
		return inp

	# 4. Out of a fight: a charge is let go without a shot, and the rifle topped up
	if float(c["charge"]) > 0.0:
		inp.reload = true
	if gun and calm_t > 2.5 and not c["reloading"] and c["reserve"] > 0 and int(c["ammo"]) < int(spec["mag_size"]):
		inp.reload = true

	# 5. A grenade being lined up (not with the feet in the fire)
	var burning := _burns(mm, c, pos)
	if burning and not nade_gone:
		nade_type = ""
	if nade_type != "":
		_line_up(mm, inp, c, b, eye, dt)
		return inp
	nade_cd -= dt
	if not zone_run and not burning:
		_think_grenade(mm, c, pos)
		if nade_type == "" and (_corner(mm, inp, c, b, eye) or _peek_over(mm, inp, c, b, map, eye, dt)):
			return inp

	# 6. Walk the plan, but never through fire: out of it if standing in it, and wait at its edge otherwise
	if zone_run and not map.wp_pos.is_empty():
		var inside: Vector3 = _nav(map, pos, _nearest_inside(mm, pos), [])
		if inside != Vector3.INF:
			_check_stuck(c, map, inside, dt)
			_move_toward(inp, c, b, map, inside, dt, true) # the ash is closing: in, at a run
			return inp
	if burning:
		_step_to(inp, pos, _out_of_fire(mm, pos)) # at once, whichever way it is looking
		inp.sprint = true
		return inp
	var mt := Vector3.INF
	if not ledge.is_empty() and g_pos == ledge["pos"]:
		mt = _nav_ledge(map, pos)
	elif g_pos != Vector3.INF:
		mt = _nav(map, pos, g_pos, g_via)
	if mt != Vector3.INF:
		_check_stuck(c, map, mt, dt)
		var far := g_pos == Vector3.INF or _xz(g_pos, pos) > 6.0
		_move_toward(inp, c, b, map, mt, dt, far and not g_quiet)
		if unstick_t > 0.0 and stuck_n >= 2:
			inp.right = unstick_side
		_tricks(mm, inp, c, b, map, mt, dt)
		return inp

	# 7. Arrived: hold the angle. Sights up, a slow sweep, a turn towards any shot heard.
	stuck_n = 0
	stuck_ref = pos
	inp.ads = gun
	inp.crouch = g_crouch
	inp.right = crowd_right
	var look := g_look
	if heard_t > 0.0 and heard != Vector3.INF:
		look = heard + Vector3(0, 1.4, 0)
	elif last_known != Vector3.INF and last_known_t > 4.5:
		look = last_known + Vector3(0, 1.4, 0) # keep the crosshair where they went out of sight
	if look != Vector3.INF and _xz(look, pos) > 1.0: # (nobody stares at their own feet)
		var sweep := sin(float(mm.tick) * 0.012 + float(index) * 1.7) * 0.18
		var d2 := look - eye
		inp.yaw = lerp_angle(c["yaw"], atan2(-d2.x, -d2.z) + sweep, minf(1.0, 4.0 * dt))
		inp.pitch = lerpf(c["pitch"], clampf(atan2(d2.y, maxf(0.001, Vector2(d2.x, d2.z).length())), -1.0, 1.0), minf(1.0, 4.0 * dt))
	else:
		scan_yaw_t -= dt
		if scan_yaw_t <= 0.0:
			scan_yaw_t = 3.0 + rng.randf() * 2.0
			scan_yaw = _open_yaw(map, eye, c["yaw"] + (rng.randf() - 0.5) * 1.2)
		inp.yaw = lerp_angle(c["yaw"], scan_yaw, minf(1.0, 3.0 * dt))
		inp.pitch = lerpf(c["pitch"], 0.0, minf(1.0, 4.0 * dt))
	return inp

## The nearest waypoint well inside the safe area, on this level if there is one: the middle itself may be a floor up, and the
## way there may lead out through the ash.
func _nearest_inside(mm: Node, pos: Vector3) -> Vector3:
	var best: Vector3 = mm.safe_zone["center"]
	var best_d := INF
	var deep: float = float(mm.safe_zone["radius"]) * 0.5
	for w: Vector3 in mm.map.wp_pos:
		var d := w.distance_to(pos) + (0.0 if absf(w.y - pos.y) < 1.5 else 30.0)
		if d < best_d and mm.in_safe_zone(w, deep):
			best_d = d
			best = w
	return best

## The quickest way out of the flames: a few steps to where nothing burns, or else the nearest waypoint that does not.
func _out_of_fire(mm: Node, pos: Vector3) -> Vector3:
	if fire_exit == Vector3.INF or _xz(fire_exit, pos) < 0.5 or _hot(mm, fire_exit) or not _open_way(mm.map, pos, fire_exit):
		fire_exit = _step_away(mm.map, pos, func(p: Vector3) -> bool: return not _hot(mm, p))
	if fire_exit != Vector3.INF:
		return fire_exit
	var best := pos + Vector3(strafe_dir * 3.0, 0, 0)
	var best_d := INF
	for w: Vector3 in mm.map.wp_pos:
		var d := w.distance_to(pos)
		if d < best_d and absf(w.y - pos.y) < 1.5 and not _hot(mm, w):
			best_d = d
			best = w
	return best

## To a ledge: walk to the spot below it, then thrust up onto it. Vector3.INF once up there.
func _nav_ledge(map: MapData, pos: Vector3) -> Vector3:
	var top: Vector3 = ledge["pos"]
	var from: Vector3 = ledge["from"]
	if _xz(top, pos) < 1.0 and absf(top.y - pos.y) < 0.6:
		return Vector3.INF
	if _xz(from, pos) < 1.2 or (pos.y > from.y + 0.4 and _xz(top, pos) < 7.0):
		return top
	if stuck_n >= 5:
		ledge = {} # cannot get there: back to the usual corner
		return Vector3.INF
	return _nav(map, pos, from, [])

const NADE_EVERY_SEC := 3.5
const ARCS := 16
## Nearer than this one of them does as much to whoever throws it.
const NADE_FROM_M := {"smoke": 7.0, "flash": 6.5, "molly": 9.0}

## What is worth throwing from here, right now: the first of these that applies. Each is an idea a bot may not have (_knows).
func _think_grenade(mm: Node, c: Dictionary, pos: Vector3) -> void:
	if nade_cd > 0.0 or not (mm.phase == "live" or mm.phase == "bomb_planted") or int(c["smokes"]) + int(c["flashes"]) + int(c["mollies"]) == 0:
		return
	# Somebody went behind cover: a flash over it and then round the corner, or fire to have them come out
	var at := last_known if last_known_t > 3.0 and last_known_t < 6.4 else Vector3.INF
	if at != Vector3.INF and _xz(at, pos) > 9.0 and _xz(at, pos) < 24.0 and _knows(mm, "flush"):
		# (the flash between the two of them: they look this way, and may be coming)
		var eyes := at + Vector3(0, 1.4, 0)
		if _throw(mm, c, "flash", eyes.lerp(pos + Vector3(0, 2.2, 0), 0.35), eyes) or _throw(mm, c, "molly", at):
			duck_t += 1.5
			return
	if mm.mode != "snd":
		return
	if mm.bomb["status"] == "planted":
		_nade_planted(mm, c, pos)
	elif c["team"] == "attack":
		_nade_attack(mm, c, pos)
	else:
		_nade_defence(mm, c, pos)

## On the way in: a smoke where the way crosses one of the long looks of the map, on the side they shoot from; at the site a smoke
## in front of a corner that sees the plant, fire into another, and a flash for the last steps.
func _nade_attack(mm: Node, c: Dictionary, pos: Vector3) -> void:
	if _cross_smoke(mm, c, pos):
		return
	var centre: Vector3 = mm.map.site(atk_site).get("center", Vector3.INF)
	var d := _xz(centre, pos) if centre != Vector3.INF else INF
	if d > 26.0 or d < 9.0 or fake_site != "" or c["has_bomb"]:
		return
	var plant := _plant_spot(mm, centre)
	for s: Dictionary in mm.map.bot_plan.get("holds", {}).get(atk_site, []):
		var corner: Vector3 = _fit(mm.map, s)["pos"]
		if not mm.map.clear_line(corner + Vector3(0, MoveSim.EYE_HEIGHT, 0), plant + Vector3(0, 1.0, 0), 0.4):
			continue
		var shut := plant + (corner - plant).limit_length(6.0)
		if _xz(corner, plant) > 8.0 and not _smoked(mm, shut) and _throw(mm, c, "smoke", shut):
			return
		if _knows(mm, "burn") and not _smoked(mm, corner) and not mm.in_fire(corner) and _throw(mm, c, "molly", corner):
			return
	# Whoever holds one of those corners looks along it: that is where the flash goes off
	for s: Dictionary in mm.map.bot_plan.get("holds", {}).get(atk_site, []):
		var f := _fit(mm.map, s)
		var eyes: Vector3 = f["pos"] + Vector3(0, 1.5, 0)
		if _throw(mm, c, "flash", eyes + (f["look"] - f["pos"]).limit_length(5.0) + Vector3(0, 0.4, 0), eyes):
			return

## With them on the way in: smoke, or fire, in the mouth they are coming through. Otherwise on the way across to the other site.
func _nade_defence(mm: Node, c: Dictionary, pos: Vector3) -> void:
	var call: Dictionary = calls.get("defense", {})
	if not call.is_empty() and mm.tick - int(call["tick"]) < 150 and _knows(mm, "shut"):
		for key: String in ["A", "B"]:
			var centre: Vector3 = mm.map.site(key).get("center", Vector3.INF)
			for way: Array in mm.map.bot_plan.get("routes", {}).get(key, []):
				var mouth := _wp(mm, way[-1])
				if mouth == Vector3.INF or _xz(call["pos"], mouth) > 16.0 or _xz(call["pos"], centre) < _xz(mouth, centre) or _smoked(mm, mouth) or mm.in_fire(mouth):
					continue
				if _throw(mm, c, "molly", mouth) or _throw(mm, c, "smoke", mouth):
					return
	_cross_smoke(mm, c, pos)

## Round the bomb. Theirs to keep: fire on it as soon as a defuse is heard. Theirs to win back: a flash and fire for the corners
## nobody has looked into, and a smoke between the bomb and where they shoot from. Never one on the bomb itself: bots do not
## shoot into smoke, so that defuse would be free (measured: 77 of 100 rounds ended defused instead of 33).
func _nade_planted(mm: Node, c: Dictionary, pos: Vector3) -> void:
	var spot: Vector3 = mm.bomb["pos"]
	var d := _xz(spot, pos)
	if c["team"] == "attack":
		if _heard_defuse(mm, pos) >= 0.0 and not _smoked(mm, spot) and not mm.in_fire(spot):
			_throw(mm, c, "molly", spot)
		return
	if d > 26.0 or posts.is_empty():
		return
	var from := last_known if last_known_t > 0.0 and last_known != Vector3.INF else _likely_corner(pos)
	if d < 14.0 and from != Vector3.INF and _knows(mm, "cover") and (_is_defuser(mm, c, spot) or mm.bomb["defuser_id"] != ""):
		var shut := spot + (Vector3(from.x, spot.y, from.z) - spot).limit_length(6.5)
		if _xz(from, spot) > 8.0 and not _smoked(mm, shut) and _throw(mm, c, "smoke", shut):
			return
	# Whoever is there watches the bomb: a flash over it is in all their eyes
	if int(mm.get_alive_counts()["attack"]) > 0 and not posts.is_empty() and _throw(mm, c, "flash", spot + Vector3(0, 2.0, 0), _likely_corner(pos)):
		return
	for p: Dictionary in posts:
		var corner: Vector3 = p["pos"]
		if p["seen"] < 0 and p["walls"] >= 3 and p["far"] > 7.0 and p["far"] < 20.0 and _knows(mm, "burn") and not _smoked(mm, corner) and not mm.in_fire(corner) \
				and _throw(mm, c, "molly", corner): # (the bomb itself has to stay in reach)
			return

## The plant spot of the round: the whole side knows which.
static func _plant_spot(mm: Node, otherwise: Vector3) -> Vector3:
	var spots: Array = mm.map.bot_plan.get("plant", {}).get(atk_site, [])
	return otherwise if spots.is_empty() else _v(spots[mm.round_number % spots.size()])

## The next place where the way ahead crosses one of the map's long looks, and the smoke that shuts it: six metres off, towards
## the end the enemy shoots from. Looked up once for each way.
func _cross_smoke(mm: Node, c: Dictionary, pos: Vector3) -> bool:
	if c["smokes"] == 0 or mm.map.sightlines.is_empty() or not _knows(mm, "cross"):
		return false
	if cross_for != nav_goal:
		cross_for = nav_goal
		cross = Vector3.INF
		var home: Vector3 = (mm.map.attack_spawns if c["team"] == "attack" else mm.map.defense_spawns)[0]
		for i in range(maxi(1, path_i), path.size()):
			var a: Vector3 = mm.map.wp_pos[path[i - 1]]
			var b: Vector3 = mm.map.wp_pos[path[i]]
			for l: Dictionary in mm.map.sightlines:
				var x: Variant = Geometry2D.segment_intersects_segment(Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(l["a"].x, l["a"].z), Vector2(l["b"].x, l["b"].z))
				if x == null:
					continue
				var end: Vector3 = l["a"] if l["a"].distance_to(home) > l["b"].distance_to(home) else l["b"]
				var at := Vector3(x.x, (a.y + b.y) / 2.0, x.y)
				if at.distance_to(end) > 14.0 and mm.map.clear_line(end + Vector3(0, 1.5, 0), at + Vector3(0, 1.2, 0), 1.0):
					cross_at = at
					cross = at + (end - at).limit_length(6.0)
					break
			if cross != Vector3.INF:
				break
	if cross == Vector3.INF or _xz(cross_at, pos) < 8.0 or _xz(cross_at, pos) > 22.0 or _smoked(mm, cross):
		return false
	var thrown := _throw(mm, c, "smoke", cross)
	cross = Vector3.INF
	return thrown

## Gets one ready for `at`, if there is one, it is a throw, and it would not do more harm than good there: a flash in the eyes of a
## team-mate close by, a fire round somebody's feet, this bot's own first of all. `eyes`: whom a flash is for; it has to go off
## where they can see it.
func _throw(mm: Node, c: Dictionary, type: String, at: Vector3, eyes: Vector3 = Vector3.INF) -> bool:
	var pos: Vector3 = c["pos"]
	if int(c[MatchManager.NADE_KEYS[type]]) == 0 or _xz(at, pos) < NADE_FROM_M[type] or _xz(at, pos) > 26.0 or at.distance_to(nade_no) < 2.0:
		return false
	if type != "smoke" and _knows(mm, "mates"):
		for o: Dictionary in mm.combatants.values():
			if not o["alive"] or o["id"] == c["id"] or mm.are_enemies(o["id"], c["id"]):
				continue
			var eye: Vector3 = o["pos"] + Vector3(0, MoveSim.EYE_HEIGHT, 0)
			if at.distance_to(o["pos"]) < 4.5 or (type == "flash" and at.distance_to(eye) < 13.0 \
					and MoveSim.forward_dir(o["yaw"], 0.0).dot((at - eye).normalized()) > 0.2 and mm.map.clear_line(eye, at, 0.4)):
				return false
	_start_nade(type, at)
	if eyes != Vector3.INF:
		nade_eyes = eyes
	return true

func _smoked(mm: Node, at: Vector3) -> bool:
	for g: Dictionary in mm.grenades:
		if g["type"] == "smoke" and _xz(g["pos"], at) < 8.0:
			return true
	return false

func _start_nade(type: String, target: Vector3) -> void:
	nade_type = type
	nade_target = target
	nade_eyes = target
	nade_t = 0.8
	nade_pitch = INF
	nade_arc = 0
	nade_miss = {"flash": 6.0, "smoke": 4.5, "molly": 3.5}[type] # further off than this is not worth throwing
	nade_gone = false

## Works out the throw, turns to it and presses the key. The arm needs a moment after that: the aim stays until it has left the hand.
func _line_up(mm: Node, inp: MoveInput, c: Dictionary, b: MoveBody, eye: Vector3, dt: float) -> void:
	nade_t -= dt
	if nade_arc == 0 and nade_t > 0.0 and (b.speed_xz() > 0.5 or not b.on_ground()):
		_aim_at(inp, c, eye, Vector3(nade_target.x, eye.y, nade_target.z), 10.0, dt) # stand first: a throw on the run goes elsewhere
		return
	if nade_arc < ARCS:
		nade_t = 0.8
		for i in 2:
			_try_arc(mm, b)
		_aim_at(inp, c, eye, Vector3(nade_target.x, eye.y, nade_target.z), 10.0, dt)
		return
	if nade_pitch == INF:
		nade_type = "" # cannot be reached from here: keep it
		nade_cd = 1.0
		nade_no = nade_target
		return
	var flat := Vector2(nade_target.x - eye.x, nade_target.z - eye.z).length()
	var off_by := _aim_at(inp, c, eye, Vector3(nade_target.x, eye.y + tan(nade_pitch) * flat, nade_target.z), 10.0, dt)
	if not nade_gone and (off_by < 0.04 or nade_t <= 0.0):
		inp.throw_grenade = nade_type
		nade_gone = true
		nade_t = mm.THROW_RELEASE_SEC + 0.05
	elif nade_gone and nade_t <= 0.0:
		if nade_type == "flash" and _knows(mm, "wait"):
			swing_t = float(mm.THROW_FUSE_SEC["flash"]) + 0.05
		nade_type = ""
		nade_cd = NADE_EVERY_SEC

## One more arc for the throw being lined up: the real flight, walls and bounces included, kept if it ends nearest to
## the spot so far. Two at a time, so nobody feels it: a whole choice at once would cost the host some 5 ms.
func _try_arc(mm: Node, b: MoveBody) -> void:
	var pitch := -0.9 + 0.14 * nade_arc
	nade_arc += 1
	var from := Vector3(b.px, b.py + MoveSim.eye_height(b) - 0.1, b.pz)
	var dir := MoveSim.forward_dir(atan2(from.x - nade_target.x, from.z - nade_target.z), pitch)
	var ball := {"pos": from + Vector3(dir.x, 0.0, dir.z) * 0.55,
		"vel": dir * float(mm.THROW_SPEED[nade_type]) + Vector3(b.vx * 0.35, mm.THROW_LIFT, b.vz * 0.35)}
	var left: float = mm.THROW_FUSE_SEC[nade_type]
	while left > 0.0 and not (nade_type == "molly" and ball.get("floor_hit", false)):
		mm.map.step_ball(ball, 1.0 / 30.0)
		left -= 1.0 / 30.0
	var miss := (ball["pos"] as Vector3).distance_to(nade_target)
	if nade_type == "flash" and not mm.map.clear_line(ball["pos"], nade_eyes, 0.3):
		miss += 4.0 # goes off behind something: only if it is right there
	if miss < nade_miss:
		nade_miss = miss
		nade_pitch = pitch
