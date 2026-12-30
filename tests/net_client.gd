extends Node
## A player in its own process, joined over the wire. tests/test_net.gd (the host) names a step in an announcement
## ("#net", step, JSON). Whose step it is plays it on real inputs and leaves <folder>/<step>.done; on "#report" both write
## what their machine saw to <folder>/<name>-<step>.json. Nobody waits by the clock, so a busy PC only makes it slower.

const PEOPLE := {"alfa": "bravo", "bravo": "alfa"}

var me := ""
var folder := ""
var pc: Node3D
var plan: Array = []       # [ticks, keys] still to play; keys as in MoveInput
var log_rows: Array = []   # one row a tick while a plan runs
var heard: Array = []      # [signal, args] since the step began
var punched := 0.0         # the furthest the aim was thrown, degrees
var _stands := {}
var _yaw := 0.0
var _pitch := 0.0

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var i := a.find("--net-client")
	me = a[i + 2]
	folder = a[i + 3]
	GameConfig.player_name = me
	var mm := MatchManager
	GameConfig.operator_attack = "vertigo"
	GameConfig.operator_defense = "tundra"
	GameConfig.finishes = {"acor": "gilt", "merlin": "ember"}
	mm.profile["mastery"] = {"acor": 100.0, "merlin": 30.0} # (on the Pilum the Fast Mag is earned, the Ember is not)
	mm.announcement.connect(_on_line)
	mm.throw_started.connect(func(id: String, type: String) -> void: heard.append(["throw_started", id, type]))
	mm.heavy_started.connect(func(id: String) -> void: heard.append(["heavy_started", id]))
	mm.shot_fired.connect(func(id: String, w: String, _f: Vector3, _t: Vector3, i: Dictionary) -> void: heard.append(["shot_fired", id, w, i["charge"]]))
	mm.bolt_stuck.connect(func(id: String, at: Vector3, _d: Vector3, _n: Vector3, _l: String) -> void: heard.append(["bolt_stuck", id, at.x, at.y, at.z]))
	mm.hit_confirmed.connect(func(id: String, dmg: int, killed: bool, _s: Dictionary) -> void: heard.append(["hit_confirmed", id, dmg, killed]))
	mm.local_player_hit.connect(func(info: Dictionary) -> void:
		heard.append(["local_player_hit", info["attacker_id"], info["amount"]])
		punched = maxf(punched, rad_to_deg(pc.aim_punch().length()))) # at its strongest: it is on its way back at once
	mm.medal_earned.connect(func(id: String, p: String) -> void: heard.append(["medal_earned", id, p]))
	mm.milestone_reached.connect(func(t: int, p: String) -> void: heard.append(["milestone_reached", t, p]))
	mm.buy_result.connect(func(good: bool, item: String, _m: String) -> void: heard.append(["buy_result", good, item]))
	mm.outro_step.connect(func(step: String, _s: float, i: Dictionary) -> void: heard.append(["outro_step", step, i.get("killer_id", ""), now()]))
	mm.playback_started.connect(func(kind: String, id: String) -> void: heard.append(["playback_started", kind, id, mm.playback["hit_t"], mm.playback["duration"], now()]))
	mm.playback_ended.connect(func(kind: String) -> void: heard.append(["playback_ended", kind, now()]))
	mm.killcam_in.connect(func(sec: float, _k: Dictionary) -> void: heard.append(["killcam_in", sec, now()]))
	mm.match_ended.connect(func(w: String, _s: Array) -> void: heard.append(["match_ended", w, now()]))
	mm.local_player_died.connect(func(_n: String, _w: String, _d: float, at: Vector3, _t: Array) -> void: pc.start_killcam(at))
	mm.match_started.connect(func(_m: String, _id: String) -> void: mm.map = load("res://tests/net_client.gd").arena())
	NetManager.connection_lost.connect(func(_r: String) -> void: get_tree().quit())
	Engine.max_fps = 120 # without a window nothing else holds it back, and the sound mixer has to keep up
	NetManager.join_game("127.0.0.1", int(a[i + 1]))
	get_tree().create_timer(180.0).timeout.connect(func() -> void: get_tree().quit()) # never left behind
	pc = load("res://scripts/player/PlayerController.gd").new()
	add_child(pc)
	get_tree().current_scene = self # the weapon view hangs its flash and shells on the scene
	pc.input_override = _keys

## The computer's clock: the same for the host and both players.
static func now() -> float:
	return Time.get_unix_time_from_system()

var _smooth := 0
func _process(d: float) -> void:
	# In, and done with loading: a second without a long frame
	_smooth = _smooth + 1 if MatchManager.active and d < 0.05 else 0
	if _smooth == 60:
		FileAccess.open("%s/%s.in" % [folder, me], FileAccess.WRITE).store_string("in")
	# Who stands and who lies, in the match and in what a killcam shows of it
	for id: String in MatchManager.combatants:
		_see("alive", id, MatchManager.combatants[id]["alive"])
		if MatchManager.playback["active"]:
			_see("shown", id, MatchManager.shown(id).get("alive", false))

func _see(what: String, id: String, up: bool) -> void:
	if _stands.get(what + id) != up:
		_stands[what + id] = up
		heard.append([what, id, up, now(), MatchManager.playback["t"]])

## Open ground, a thin wall to run on. The host uses the same one.
static func arena() -> MapData:
	var m := MapData.flat()
	m.bomb_sites.append({"id": "A", "name": "A", "min": Vector3(80, 0, 80), "max": Vector3(84, 0, 84), "center": Vector3(82, 0, 82)})
	m.add_box(Vector3(40.5, 0, -100), Vector3(40.7, 12, 100), true, "wall_east") # 0.2 m: thinner than any house wall
	return m

func _keys() -> MoveInput:
	var mm := MatchManager
	var c: Dictionary = mm.combatants.get(mm.local_id, {})
	punched = maxf(punched, rad_to_deg(pc.aim_punch().length()))
	if not c.is_empty():
		var b: MoveBody = mm.get_body(mm.local_id)
		log_rows.append([b.py, b.boost, str(c["move_state"]), int(c["ammo"]), str(c["nade"]), str(c["active_slot"]),
			mm.bullets.size(), c["charge"], _other().get("charge", 0.0), c["reload_stage"],
			_other().get("ammo", -1), _other().get("reload_stage", "")])
	if plan.is_empty():
		return null # hands off the keys: the controller's own aim, punch and all
	var now: Array = plan[0]
	var k: Dictionary = now[1]
	var inp := MoveInput.new()
	inp.yaw = _yaw
	inp.pitch = _pitch
	for key: String in k.keys():
		inp.set(key, k[key])
	_yaw = inp.yaw
	_pitch = inp.pitch
	for once: String in ["jump_pressed", "crouch_pressed", "fire_pressed", "select_slot", "throw_grenade", "use_streak"]:
		k.erase(once)
	now[0] -= 1
	if now[0] <= 0:
		plan.pop_front()
	return inp

func _other() -> Dictionary:
	for c: Dictionary in MatchManager.combatants.values():
		if c["name"] == PEOPLE[me]:
			return c
	return {}

func _aim_at(height: float) -> Dictionary:
	var mm := MatchManager
	var d: Vector3 = _other()["view_pos"] + Vector3(0, height, 0) - (mm.local_combatant()["pos"] as Vector3) - Vector3(0, MoveSim.EYE_HEIGHT, 0)
	return {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length())}

func _on_line(title: String, step: String, text: String) -> void:
	if title == "#report":
		_report(step)
	if title != "#net":
		return
	var o: Dictionary = JSON.parse_string(text) if text != "" else {}
	var mm := MatchManager
	heard.clear()
	log_rows.clear()
	punched = 0.0
	if o["who"] == me:
		# A moment for the last snapshots of where the host put us
		await get_tree().create_timer(0.4).timeout
		mm.corrections = 0
		mm.worst_correction = 0.0
		mm.teleports = 0
		log_rows.clear()
		match str(o.get("do", "")):
			"look":
				GameConfig.operator_attack = o["attack"]
				NetManager.tell_look()
			"buy":
				for item: String in o["items"]:
					mm.try_buy(mm.local_id, item)
			"keys":
				plan = []
				for row: Array in o["plan"]:
					plan.append([int(row[0]), row[1]])
			"shoot":
				var at := _aim_at(float(o["height"]))
				var held := at.duplicate()
				held["ads"] = true
				var shot := held.duplicate()
				shot["fire"] = true
				shot["fire_pressed"] = true
				plan = [[int(o.get("hold", 50)), held.duplicate()], [int(o.get("trigger", 4)), shot], [20, held.duplicate()]]
			"calls": # [method of NetManager, its arguments]
				for call: Array in o["calls"]:
					NetManager.callv(call[0], call[1])
			"freeze":
				OS.delay_msec(int(o["msec"]))
			"profile":
				mm.load_profile("%s/%s-profile.cfg" % [folder, me])
		while not plan.is_empty():
			await get_tree().physics_frame
		FileAccess.open("%s/%s.done" % [folder, step], FileAccess.WRITE).store_string("done")

func _report(step: String) -> void:
	var mm := MatchManager
	var c := mm.local_combatant()
	var gun: Dictionary = mm.spec_of(mm.local_id, c.get("weapon", "shrike"))
	var out := {"name": me, "active": mm.active, "phase": mm.phase, "map": mm.map_id, "lobby": mm.lobby_state, "connected": NetManager.is_connected_client,
		"spec": [gun["mag_size"], gun["reload_time"] / WeaponDB.get_spec(c.get("weapon", "shrike"))["reload_time"]],
		"id": mm.local_id, "heard": heard, "rows": log_rows, "punched": punched, "corrections": mm.corrections,
		"worst": mm.worst_correction, "teleports": mm.teleports, "hp": c.get("hp", -1), "money": c.get("money", -1), "ammo": c.get("ammo", -1),
		"flashes": c.get("flashes", -1), "smokes": c.get("smokes", -1), "weapon": c.get("primary_weapon", ""),
		"other_nade": _other().get("nade", ""), "other_look": [_other().get("skin"), _other().get("finishes")], "sees_through_walls": mm.combatants.keys().filter(func(id: String) -> bool: return mm.reveals(id)), "emp_jammed": mm.is_emp_jammed(c), "emp_attack": float(mm.intel["attack"].get("emp", 0.0)), "profile": mm.profile, "yaw": pc.yaw, "body": pc.avatar != null, "team": c.get("team", "")}
	var path := "%s/%s-%s.json" % [folder, me, step]
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)
