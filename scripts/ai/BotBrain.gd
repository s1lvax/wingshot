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
const SKILL := {
	"easy": {"reaction": 0.7, "aim_speed": 3.0, "turn": 3.2, "tracking": 0.3, "aim_error": 0.085, "move_miss": 2.0, "dist_miss": 0.8,
		"overshoot": 0.45, "scope_hold": 0.55, "shot_delay": 0.6, "fov": 0.8, "headshot": 0.02},
	"medium": {"reaction": 0.35, "aim_speed": 4.8, "turn": 5.0, "tracking": 0.5, "aim_error": 0.06, "move_miss": 1.1, "dist_miss": 0.6,
		"overshoot": 0.3, "scope_hold": 0.32, "shot_delay": 0.25, "fov": 1.0, "headshot": 0.06},
	"hard": {"reaction": 0.27, "aim_speed": 6.5, "turn": 6.5, "tracking": 0.72, "aim_error": 0.04, "move_miss": 1.0, "dist_miss": 0.4,
		"overshoot": 0.18, "scope_hold": 0.2, "shot_delay": 0.1, "fov": 1.15, "headshot": 0.12, "lead": 0.6},
	"elite": {"reaction": 0.2, "aim_speed": 9.0, "turn": 9.0, "tracking": 0.9, "aim_error": 0.022, "move_miss": 0.3, "dist_miss": 0.2,
		"overshoot": 0.08, "scope_hold": 0.08, "shot_delay": 0.0, "fov": 1.4, "headshot": 0.25, "lead": 0.95},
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

var role: String
var index: int
var rng := RandomNumberGenerator.new()

# The round's plan
var slot: int = 0
var route: Array = []
var lurk: Dictionary = {}
var lurk_until: float = 0.0
var ledge: Dictionary = {}
var on_ledge: bool = false
var job: String = ""              # attack: entry, util, lurk, long or nothing special
var route_i: int = 0              # which of the ways in
var stage_i: int = 0              # which point of the route it waits at
var stage := Vector3.INF          # where to wait before the hit, and until when (phase_timer counts down)
var go_t: float = INF
var fake_site: String = ""        # shows up here first, until go_t
var def_key: String = ""          # defence: the place to hold this round when it is not the usual one
var push := Vector3.INF           # defence: out to here while phase_timer is above push_until
var push_until: float = INF

# Getting there
var path := PackedInt32Array()
var path_i: int = 0
var nav_goal := Vector3.INF
var stuck_ref := Vector3.ZERO
var stuck_t: float = 1.0
var stuck_n: int = 0
var unstick_t: float = 0.0
var unstick_side: float = 1.0
var jump_was: bool = false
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
var nade_t: float = 0.0
var nade_pitch: float = INF  # how high to throw it, worked out when the arm goes up
var nade_arc: int = 0        # arcs tried so far, of ARCS
var nade_miss: float = 0.0   # how far off the best one ends
var nade_gone: bool = false  # the key is pressed, the arm is going
var nade_cd: float = 0.0     # seconds until the next one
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

func _init(p_role: String, p_index: int) -> void:
	role = p_role
	index = p_index
	rng.randomize()
	strafe_dir = -1.0 if rng.randf() < 0.5 else 1.0
	scan_t = rng.randf() * SCAN_EVERY

func on_spawn() -> void:
	path = PackedInt32Array()
	path_i = 0
	nav_goal = Vector3.INF
	stuck_n = 0
	stuck_t = 1.0
	unstick_t = 0.0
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
	roam = Vector3.INF
	on_ledge = false

static func _v(d: Variant) -> Vector3:
	return MapData._v(d)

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
	# the ways in are dealt out afresh every round
	var order: Array = range(maxi(1, routes.size()))
	order.shuffle()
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
		br.on_ledge = false
		if pushers > 0 and lane != Vector3.INF and key != "mid":
			pushers -= 1
			br.push = lane
			br.push_until = round_time - randf_range(18.0, 28.0)
			continue
		# Now and then a defender takes a ledge near its site instead of its usual corner
		if key != "mid" and randf() < 0.3:
			var home: Vector3 = mm.map.site(key).get("center", Vector3.ZERO)
			for l: Dictionary in free_ledges:
				if l["pos"].distance_to(home) < 30.0:
					br.ledge = l
					free_ledges.erase(l)
					break

func _set_route(mm: Node) -> void:
	var routes: Array = mm.map.bot_plan.get("routes", {}).get(atk_site, [])
	route = routes[route_i % routes.size()] if not routes.is_empty() else []
	nav_goal = Vector3.INF

## What to buy this round. Mid players like the fast Velox, site anchors the forgiving Tormenta. A better rifle
## has to leave a cushion for next round; with only the revolver, the cheap Pilum is bought as soon as it can be.
func choose_purchases(c: Dictionary) -> Array[String]:
	var items: Array[String] = []
	var budget: int = c["money"]
	var eco: Dictionary = WeaponDB.ECONOMY
	var cost := func(id: String) -> int: return int(WeaponDB.WEAPONS[id]["cost"])
	if c["primary_weapon"] in ["", "merlin"]:
		var pick := ""
		if budget >= cost.call("peregrine") + 1000 and rng.randf() < 0.4:
			pick = "peregrine"
		elif role != "mid" and budget >= cost.call("harrier") + 600:
			pick = "harrier"
		elif budget >= cost.call("kestrel") + 900:
			pick = "kestrel"
		elif c["primary_weapon"] == "" and budget >= cost.call("merlin") and rng.randf() >= PRECISION_SHARE:
			pick = "merlin"
		if pick not in ["", "merlin"] and rng.randf() < PRECISION_SHARE:
			var other: String = ["acor", "brecha", "virote"][rng.randi() % 3]
			if budget >= cost.call(other) + 900:
				pick = other
		if pick != "":
			items.append(pick)
			budget -= cost.call(pick)
	# A better sidearm: in a round without a rifle if two throwables still fit, otherwise only from money to spare
	if c["secondary_weapon"] == WeaponDB.STARTER_WEAPON:
		var side: String = ["estalo", "fagulha"][rng.randi() % 2]
		var pair := int(eco["smoke_cost"]) + int(eco["molly_cost"] if c["team"] == "defense" else eco["flash_cost"])
		if budget - cost.call(side) >= (pair if c["primary_weapon"] == "" and items.is_empty() else 3000):
			items.append(side)
			budget -= cost.call(side)
	# One kit for sure; the others only when it leaves two throwables
	if c["team"] == "defense" and not c["has_defuse_kit"] and budget >= int(eco["defuse_kit_cost"]) + (0 if index == 0 else int(eco["molly_cost"]) + int(eco["smoke_cost"])):
		items.append("defuse_kit")
		budget -= int(eco["defuse_kit_cost"])
	# Throwables: two with whatever is there (attackers to go in with, defenders to hold a way in), the rest of
	# the pockets only from money the next round does not need
	var keys: Dictionary = MatchManager.NADE_KEYS
	var list: Array[String] = ["smoke", "flash", "molly", "flash", "smoke", "molly"]
	if c["team"] == "defense":
		list = ["molly", "smoke", "flash", "smoke", "molly", "flash"]
	var have := {}
	for i in list.size():
		var item := list[i]
		var price := int(eco[item + "_cost"])
		var n: int = have.get(item, int(c[keys[item]]))
		if n < int(WeaponDB.GRENADE_CAPS[item]) and budget - price >= (0 if items.count("smoke") + items.count("flash") + items.count("molly") < 2 else 1500):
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
	return not mm.smoke_blocks(eye, dest)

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

func _closest_of_team(mm: Node, c: Dictionary, to: Vector3) -> bool:
	var mine := _xz(c["pos"], to)
	for o: Dictionary in mm.combatants.values():
		if o["alive"] and o["team"] == c["team"] and o["id"] != c["id"] and _xz(o["pos"], to) < mine - 0.5:
			return false
	return true

func _spot(list: Array, i: int) -> Dictionary:
	return list[i % list.size()] if not list.is_empty() else {}

func _use_spot(s: Dictionary) -> void:
	g_pos = _v(s["pos"])
	g_look = _v(s["look"]) if s.has("look") else Vector3.INF
	g_crouch = bool(s.get("crouch", false))

## Where this bot should be and what it should be doing there.
func _decide(mm: Node, c: Dictionary, dt: float, has_enemy: bool) -> void:
	g_pos = Vector3.INF
	g_via = []
	g_look = Vector3.INF
	g_crouch = false
	g_interact = false
	g_quiet = false
	var map: MapData = mm.map
	var pos: Vector3 = c["pos"]
	var bomb: Dictionary = mm.bomb
	var plan: Dictionary = map.bot_plan
	last_known_t -= dt

	if mm.mode != "snd":
		if last_known != Vector3.INF and last_known_t > 0.0 and _xz(last_known, pos) > 3.0:
			g_pos = last_known
			return
		last_known = Vector3.INF
		roam_t -= dt
		if roam == Vector3.INF or roam_t <= 0.0 or _xz(roam, pos) < 3.0:
			roam = map.wp_pos[rng.randi() % map.wp_pos.size()] if not map.wp_pos.is_empty() else pos
			roam_t = 25.0
		g_pos = roam
		return

	if c["team"] == "attack":
		if bomb["status"] == "planted":
			# Guard the bomb from an authored spot that watches it
			var s := _spot(plan.get("postPlant", {}).get(bomb["site"], []), slot)
			if s.is_empty():
				g_pos = bomb["pos"] + Vector3(4.0 if slot % 2 == 0 else -4.0, 0, 4.0)
			else:
				_use_spot(s)
			g_look = bomb["pos"] if g_look == Vector3.INF else g_look
			return
		if bomb["status"] == "dropped" and _closest_of_team(mm, c, bomb["pos"]):
			g_pos = bomb["pos"]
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
		if c["has_bomb"]:
			var spots: Array = plan.get("plant", {}).get(atk_site, [])
			var target: Vector3 = _v(spots[slot % spots.size()]) if not spots.is_empty() else site.get("center", pos)
			var here: Dictionary = map.site_at(pos)
			var in_site: bool = not here.is_empty() and here["id"] == atk_site
			if in_site and (_xz(target, pos) < 1.3 or mm.phase_timer < 25.0):
				# Plant. With an enemy in view only when the clock leaves no choice.
				g_interact = not has_enemy or mm.phase_timer < 10.0
				g_crouch = true
				g_pos = Vector3.INF
				return
			g_pos = target
			g_via = route
			return
		if not lurk.is_empty() and mm.phase == "live" and mm.phase_timer > lurk_until:
			_use_spot(lurk)
			g_quiet = true
			return
		# Take the site and cover the plant from a spot that watches it
		var cover := _spot(plan.get("postPlant", {}).get(atk_site, []), slot)
		if cover.is_empty():
			g_pos = site.get("center", pos)
		else:
			_use_spot(cover)
		g_via = route
		return

	# Defence
	if bomb["status"] == "planted":
		var d := _xz(bomb["pos"], pos)
		if _closest_of_team(mm, c, bomb["pos"]) or d < 10.0:
			var left_needed := _defuse_time(c) * (1.0 - float(c["defusing"]))
			if d < 1.9 and absf(bomb["pos"].y - pos.y) < 1.5 and (bomb["defuser_id"] == "" or bomb["defuser_id"] == c["id"]):
				# Stick the defuse when there is no time to fight first
				g_interact = not has_enemy or float(bomb["fuse"]) < left_needed + 1.5
				g_crouch = true
				if g_interact:
					return
			g_pos = bomb["pos"]
			return
		var hs := _spot(plan.get("holds", {}).get(bomb["site"], []), slot + 1)
		if not hs.is_empty():
			_use_spot(hs)
		else:
			g_pos = bomb["pos"] + Vector3(strafe_dir * 4.5, 0, -3.5)
		g_look = bomb["pos"]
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
		if minf(da, db) < 32.0 and (key == "mid" or call["bomb"]):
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

func _hold(mm: Node, c: Dictionary, key: String, has_enemy: bool) -> void:
	var pos: Vector3 = c["pos"]
	# Lost sight of an attacker close by: push to where they were instead of waiting
	if last_known != Vector3.INF and not has_enemy and last_known_t > 0.0:
		var d := _xz(last_known, pos)
		if d > 4.0 and d < 22.0:
			g_pos = last_known
			return
	if last_known_t <= 0.0:
		last_known = Vector3.INF
	if not ledge.is_empty():
		g_pos = ledge["pos"]
		return
	var s := _spot(mm.map.bot_plan.get("holds", {}).get(key, []), slot)
	if s.is_empty():
		var fallback: String = {"A": "siteA", "B": "siteB", "mid": "mid"}[key]
		g_pos = mm.map.bot_holds.get(fallback, pos)
	else:
		_use_spot(s)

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
	if not carrier["is_bot"]:
		turn = there < here - 15.0
	elif carrier["id"] == c["id"] and not atk_rotated and mm.phase_timer > 45.0 and here > 25.0:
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
	# Skip the first waypoint when it lies behind the bot
	if path.size() > 1 and _xz(map.wp_pos[path[1]], pos) < _xz(map.wp_pos[path[1]], map.wp_pos[path[0]]):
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
		if _xz(w, pos) < maxf(1.0, map.wp_radius[path[path_i]]) + 0.3 and absf(w.y - pos.y) < 1.8:
			path_i += 1
		else:
			return w
	return goal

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

func _move_toward(inp: MoveInput, c: Dictionary, b: MoveBody, map: MapData, mt: Vector3, dt: float, sprint: bool) -> void:
	var pos: Vector3 = c["pos"]
	var want_yaw := atan2(-(mt.x - pos.x), -(mt.z - pos.z))
	inp.yaw = lerp_angle(c["yaw"], want_yaw, minf(1.0, 9.0 * dt))
	var flat := _xz(mt, pos)
	inp.pitch = lerpf(c["pitch"], clampf(atan2(mt.y - pos.y, maxf(2.0, flat)) * 0.6, -0.5, 0.5), minf(1.0, 5.0 * dt))
	# Keys relative to where it faces, so a slow turn does not walk it into the wall
	var rel := angle_difference(inp.yaw, want_yaw)
	inp.forward = cos(rel)
	inp.right = -sin(rel) + crowd_right
	inp.sprint = sprint and absf(rel) < 0.5

	# Something knee-high or more in the way, or the next point is up a ledge: thruster
	var dir := Vector3(-sin(want_yaw), 0.0, -cos(want_yaw))
	var blocked := map.raycast(pos + Vector3(0, 0.78, 0), dir, 1.05)
	var climbing: bool = not b.on_ground() and mt.y > pos.y + 0.3 and jump_was
	var want_jump: bool = blocked or climbing or unstick_t > 0.0
	if want_jump:
		# The boost is a second press: in the air with the first one still held, the key comes up for a moment
		inp.jump = not (climbing and b.thrust_cut)
		inp.jump_pressed = inp.jump and not jump_was
	jump_was = want_jump and inp.jump

## Movement a person would show off with on a long open leg: a wall-run along a wall beside the way, or a
## sprint slide. One at a time, with a rest between.
func _tricks(inp: MoveInput, c: Dictionary, b: MoveBody, map: MapData, mt: Vector3, dt: float) -> void:
	trick_cd -= dt
	var pos: Vector3 = c["pos"]
	var chest := pos + Vector3(0, 1.0, 0)
	var right := Vector3(cos(inp.yaw), 0.0, -sin(inp.yaw))
	if trick == "wall_approach":
		# Drift over to the wall at a sprint, jump when the shoulder is nearly on it
		trick_t -= dt
		inp.forward = 1.0
		inp.sprint = true
		inp.right = trick_side * 0.7
		if map.raycast(chest, right * trick_side, 1.0):
			inp.jump = true
			inp.jump_pressed = true
			trick = "wallrun"
			trick_t = 1.7
		elif trick_t <= 0.0:
			trick = ""
		return
	if trick == "wallrun":
		# No thruster here: it would lift off the wall. Lean in, run, kick off before the wall lets go.
		trick_t -= dt
		inp.forward = 1.0
		inp.sprint = true
		inp.right = trick_side * 0.3
		inp.jump = false
		inp.jump_pressed = false
		if b.wallrunning() and (trick_t < 0.45 or _xz(mt, pos) < 2.5):
			inp.jump = true
			inp.jump_pressed = true
			trick = ""
		elif trick_t <= 0.0 or (b.on_ground() and trick_t < 1.3):
			trick = ""
		return
	if trick == "slide":
		trick_t -= dt
		inp.crouch = true
		if trick_t <= 0.0:
			trick = ""
		return
	if trick_cd > 0.0 or not inp.sprint or not b.on_ground() or b.speed_xz() < 6.5:
		return
	if _xz(mt, pos) < 9.0 or absf(mt.y - pos.y) > 0.4:
		return
	trick_cd = 0.5
	if map.raycast(chest, MoveSim.forward_dir(inp.yaw, 0.0), 9.0):
		return
	for side: float in [1.0, -1.0]:
		if map.raycast(chest, right * side, 3.2) and map.hit_box >= 0 and map.runnable[map.hit_box] == 1 and rng.randf() < 0.7:
			# The wall has to go on for the length of the run, not end at a doorway
			var along := chest + MoveSim.forward_dir(inp.yaw, 0.0) * 5.0
			if not map.raycast(along, right * side, 3.6) or map.runnable[map.hit_box] == 0:
				continue
			trick = "wall_approach"
			trick_side = side
			trick_t = 0.9
			trick_cd = 4.0 + rng.randf() * 3.0
			return
	if b.boost >= 60.0 and rng.randf() < 0.12:
		trick = "slide"
		trick_t = 0.55
		trick_cd = 5.0 + rng.randf() * 4.0
		inp.crouch = true
		inp.crouch_pressed = true

func _check_stuck(c: Dictionary, map: MapData, dt: float) -> void:
	unstick_t -= dt
	stuck_t -= dt
	if stuck_t > 0.0:
		return
	stuck_t = 1.0
	var pos: Vector3 = c["pos"]
	if pos.distance_to(stuck_ref) < 0.5:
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
	inp.select_slot = _slot_to_hold(mm, c, close)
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
	if c["hp"] < last_hp:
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
		last_enemy_id = ""
		has_last_dir = false
		calm_t += dt
	elif last_enemy_id != enemy_id:
		last_enemy_id = enemy_id
		has_last_dir = false
		reaction_t = float(skill["reaction"]) * rng.randf_range(0.8, 1.25)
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

	# 3. A fight. Until the reaction time is up the bot carries on with what it was doing.
	if fighting:
		calm_t = 0.0
		nade_type = ""
		trick = ""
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

		# Like a player with a bolt gun: sidestep while the next round chambers, stand to line up the shot
		strafe_t -= dt
		if strafe_t <= 0.0:
			strafe_dir = -strafe_dir
			strafe_t = 0.45 + rng.randf() * 0.7
		if shot_t > 0.0:
			inp.right = strafe_dir * 0.75
		if not gun:
			inp.forward = 1.0 # a knife has to get there
			inp.sprint = dist > 4.0
		elif dist > 22.0 and not g_quiet:
			inp.forward = 0.45
		elif dist < 6.0:
			inp.forward = -0.45
		inp.crouch = g_crouch and g_pos != Vector3.INF and _xz(g_pos, pos) < 1.0
		if zone_run:
			# Fighting at the edge of the safe area: the feet go inwards whatever the hands do
			var to_mid: Vector3 = mm.safe_zone["center"] - pos
			var inward := Vector2(to_mid.x, to_mid.z).normalized()
			inp.forward = inward.dot(Vector2(-sin(inp.yaw), -cos(inp.yaw)))
			inp.right = inward.dot(Vector2(cos(inp.yaw), -sin(inp.yaw)))

		# Sights up, then fire once the crosshair has settled on its aim point
		inp.ads = gun
		var off := maxf(absf(angle_difference(inp.yaw, want_yaw)), absf(want_pitch - inp.pitch))
		var settled := off < atan2(0.2, dist)
		var close_enough := shot_t < -PATIENCE_SEC and off < atan2(1.5, dist)
		scope_t = scope_t + dt if c["ads_progress"] >= WeaponDB.SCOPE_IN else 0.0
		var sights_up: bool = not gun or scope_t >= float(skill["scope_hold"]) or (c["reload_stage"] != "" and int(c["ammo"]) > 0 and dist < HIP_M)
		# Only at someone it can see right now: never through smoke, never at where they were
		var ready: bool = sights_up and dist < float(spec["range_m"]) and shot_t <= 0.0 and (settled or close_enough) and absf(over_yaw) < atan2(0.6, dist) and _sees(mm, eye, enemy)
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
		# Now and then a flash at mid range; hurt, a smoke to get out of it
		if dist > 12.0 and dist < 30.0 and nade_cd <= 0.0 and rng.randf() < (0.03 if int(c["hp"]) < 50 else 0.008):
			inp.throw_grenade = "smoke" if int(c["hp"]) < 50 and c["smokes"] > 0 else ("flash" if c["flashes"] > 0 else "")
			if inp.throw_grenade != "":
				nade_cd = NADE_EVERY_SEC
		return inp

	# 4. Out of a fight: a charge is let go without a shot, and the rifle topped up
	if float(c["charge"]) > 0.0:
		inp.reload = true
	if gun and calm_t > 2.5 and not c["reloading"] and c["reserve"] > 0 and int(c["ammo"]) < int(spec["mag_size"]):
		inp.reload = true

	# 5. A grenade being lined up. The arm needs a moment after the key: the aim stays until it has left the hand.
	if nade_type != "":
		nade_t -= dt
		if nade_arc < ARCS:
			nade_t = 0.8
			_try_arc(mm, b)
			_aim_at(inp, c, eye, Vector3(nade_target.x, eye.y, nade_target.z), 10.0, dt)
			return inp
		if nade_pitch == INF:
			nade_type = "" # cannot be reached from here: keep it
			nade_cd = 1.5
			return inp
		var flat := Vector2(nade_target.x - pos.x, nade_target.z - pos.z).length()
		var off_by := _aim_at(inp, c, eye, Vector3(nade_target.x, eye.y + tan(nade_pitch) * flat, nade_target.z), 10.0, dt)
		if not nade_gone and (off_by < 0.04 or nade_t <= 0.0):
			inp.throw_grenade = nade_type
			nade_gone = true
			nade_t = mm.THROW_RELEASE_SEC + 0.05
		elif nade_gone and nade_t <= 0.0:
			nade_type = ""
			nade_cd = NADE_EVERY_SEC
		return inp
	nade_cd -= dt
	_think_grenade(mm, c, pos)

	# 6. Walk the plan, but never through fire: out of it if standing in it, and wait at its edge otherwise
	if zone_run and not map.wp_pos.is_empty():
		var inside: Vector3 = _nav(map, pos, _nearest_inside(mm, pos), [])
		if inside != Vector3.INF:
			_check_stuck(c, map, dt)
			_move_toward(inp, c, b, map, inside, dt, true) # the ash is closing: in, at a run
			return inp
	var burning: bool = not mm.fires.is_empty() and mm.in_fire(pos)
	if burning:
		var away := _nearest_out_of_fire(mm, pos)
		_move_toward(inp, c, b, map, away, dt, true)
		return inp
	var mt := Vector3.INF
	if not ledge.is_empty() and g_pos == ledge["pos"] and not on_ledge:
		mt = _nav_ledge(map, pos)
	elif g_pos != Vector3.INF:
		mt = _nav(map, pos, g_pos, g_via)
	if mt != Vector3.INF:
		_check_stuck(c, map, dt)
		var far := g_pos == Vector3.INF or _xz(g_pos, pos) > 6.0
		_move_toward(inp, c, b, map, mt, dt, far and not g_quiet)
		if not mm.fires.is_empty():
			var ahead := pos + Vector3(mt.x - pos.x, 0.0, mt.z - pos.z).normalized() * 1.7
			if mm.in_fire(ahead):
				inp.forward = 0.0
				inp.right = 0.0
				inp.sprint = false
				inp.ads = gun
				stuck_ref = Vector3.INF # waiting, not stuck
				return inp
		if unstick_t > 0.0 and stuck_n >= 2:
			inp.right = unstick_side
		_tricks(inp, c, b, map, mt, dt)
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
	if look != Vector3.INF:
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

## The nearest waypoint well inside the safe area, on this level if there is one: the middle itself may be a
## floor up, and the way there may lead out through the ash.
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

## The nearest waypoint that is not burning.
func _nearest_out_of_fire(mm: Node, pos: Vector3) -> Vector3:
	var best := pos + Vector3(strafe_dir * 3.0, 0, 0)
	var best_d := INF
	for w: Vector3 in mm.map.wp_pos:
		var d := w.distance_to(pos)
		if d < best_d and absf(w.y - pos.y) < 1.5 and not mm.in_fire(w):
			best_d = d
			best = w
	return best

## To a ledge: walk to the spot below it, then thrust up onto it.
func _nav_ledge(map: MapData, pos: Vector3) -> Vector3:
	var top: Vector3 = ledge["pos"]
	if _xz(top, pos) < 1.0 and absf(top.y - pos.y) < 0.6:
		on_ledge = true
		return Vector3.INF
	var from: Vector3 = ledge["from"]
	if pos.y > from.y + 0.4 or _xz(from, pos) < 1.2:
		jump_was = jump_was or pos.y <= from.y + 0.4
		return top
	if stuck_n >= 5:
		ledge = {} # cannot get up there: back to the usual corner
		return Vector3.INF
	return _nav(map, pos, from, [])

const NADE_EVERY_SEC := 3.5
const ARCS := 16

func _think_grenade(mm: Node, c: Dictionary, pos: Vector3) -> void:
	if mm.mode != "snd" or nade_cd > 0.0 or not (mm.phase == "live" or mm.phase == "bomb_planted"):
		return
	var attacking: bool = c["team"] == "attack"
	if mm.bomb["status"] == "planted":
		var spot: Vector3 = mm.bomb["pos"]
		var db := _xz(spot, pos)
		if attacking and mm.bomb["defuser_id"] != "" and c["mollies"] > 0 and db > 6.0 and db < 26.0:
			_start_nade("molly", spot) # fire on the bomb while someone is defusing it
			return
		if not attacking and db > 9.0 and db < 24.0:
			# Blind whoever watches the bomb. No smoke on it: bots do not shoot into smoke, so the defuse would be free
			# (measured: 77 of 100 rounds ended defused instead of 33)
			if c["flashes"] > 0:
				_start_nade("flash", spot)
				return
	elif attacking and not c["has_bomb"]:
		# Going in: one smoke, on the defenders' side of the site (on the bomb itself it would hide whoever defuses),
		# then flashes
		var centre: Vector3 = mm.map.site(atk_site).get("center", Vector3.INF)
		var d := _xz(centre, pos) if centre != Vector3.INF else INF
		if d > 11.0 and d < 25.0:
			var shut := centre
			if not mm.map.defense_spawns.is_empty():
				var way: Vector3 = mm.map.defense_spawns[0] - centre
				shut += Vector3(way.x, 0.0, way.z).normalized() * 9.0
			if c["smokes"] > 0 and not _smoked(mm, shut):
				_start_nade("smoke", shut)
				return
			if c["flashes"] > 0:
				_start_nade("flash", centre)
				return
	# Where an enemy went behind cover, or a team-mate has just called one: fire flushes them out or keeps them there,
	# a flash goes in first, and a defender shuts the way in with smoke
	var at := last_known if last_known_t > 3.0 and last_known_t < 6.2 else Vector3.INF
	var call: Dictionary = calls.get(c["team"], {})
	if at == Vector3.INF and not call.is_empty() and mm.tick - int(call["tick"]) < 180:
		at = call["pos"]
	if at == Vector3.INF or rng.randf() > 0.03:
		return
	var away := _xz(at, pos)
	if away < 10.0 or away > 26.0:
		return
	if c["mollies"] > 0:
		_start_nade("molly", at)
	elif c["flashes"] > 0:
		_start_nade("flash", at)
	elif not attacking and c["smokes"] > 0 and not _smoked(mm, at):
		_start_nade("smoke", at)

func _smoked(mm: Node, at: Vector3) -> bool:
	for g: Dictionary in mm.grenades:
		if g["type"] == "smoke" and _xz(g["pos"], at) < 8.0:
			return true
	return false

func _start_nade(type: String, target: Vector3) -> void:
	nade_type = type
	nade_target = target
	nade_t = 0.8
	nade_pitch = INF
	nade_arc = 0
	nade_miss = {"flash": 6.0, "smoke": 4.5, "molly": 3.5}[type] # further off than this is not worth throwing
	nade_gone = false

## One more arc for the throw being lined up: the real flight, walls and bounces included, kept if it ends nearest to
## the spot so far. One a tick, so nobody feels it: a whole choice at once would cost the host some 5 ms.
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
	if miss < nade_miss:
		nade_miss = miss
		nade_pitch = pitch
