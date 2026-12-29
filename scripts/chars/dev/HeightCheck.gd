extends Node
## Are bodies drawn at the right height in a killcam or replay? Logs every bot of a real round while it is live, plays
## the same seconds back, and compares root and lowest limb with the live ones and with what the player stood on.
##   godot --headless --audio-driver Dummy --path . res://scripts/chars/dev/height_check.tscn -- --host --mode snd --autoplay
## `--hold x,z` keeps one bot at that place, as the staged replay does, and says what it stands on.

const LIVE_SEC := 7.0
var t := 0.0
var live := {}        # id -> [[stamp, root y, lowest limb y, support y, kind]]
var back := {}
var hold: Variant = null
var held := ""
var phase := 0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--hold" in args:
		var p: PackedStringArray = args[args.find("--hold") + 1].split(",")
		hold = Vector2(float(p[0]), float(p[1]))
	MatchManager.config["buy_time"] = 3.0
	add_child((load("res://scenes/Main.tscn") as PackedScene).instantiate())
	process_priority = 1000      # after every body has been moved and posed

func _process(delta: float) -> void:
	var mm := MatchManager
	if mm.phase != "live" and phase == 0:
		return
	if phase == 0:
		t += delta
		var n := 0
		for id: String in mm.combatants:
			mm.combatants[id]["hp"] = 100      # nobody dies: seven clean seconds of everyone
			n += 1
			var b: MoveBody = mm.get_body(id)
			if id == mm.local_id:
				continue
			if hold != null and held == "" and mm.combatants[id]["team"] == "defense":
				held = id
			if id == held:
				b.px = hold.x
				b.pz = hold.y
				b.vx = 0.0
				b.vz = 0.0
			elif n % 3 == 0 and b.on_ground() and int(t / 1.5) != int((t - delta) / 1.5):
				b.vy = 6.5      # a certain jump now and then; the rest is the bots' own
				b.state = MoveBody.AIRBORNE
			elif n % 3 == 1:
				b.vx = 0.0      # and somebody who stands
				b.vz = 0.0
		_log(live, float(mm._rec_clock) - 1.0 + mm.tick_fraction())
		if t > LIVE_SEC:
			phase = 1
			mm.start_playback("killcam", mm.local_id, float(mm._rec_clock) - 6.0 / mm.TICK, float(mm._rec_clock) - 2.0)
	elif mm.playback["active"]:
		_log(back, mm._pb_stamp)
	elif phase == 1:
		phase = 2
		_report()
		get_tree().quit()

func _log(into: Dictionary, stamp: float) -> void:
	var mm := MatchManager
	for av: Avatar in get_tree().get_nodes_in_group(&"avatars"):
		var id := av.combatant_id
		var c: Dictionary = mm.shown(id)
		if id == mm.local_id or c.is_empty() or not c["alive"] or not av.is_visible_in_tree():
			continue
		var low := 1e9
		for area: Area3D in av.hit_areas():
			for cs in area.get_children():
				if cs is CollisionShape3D:
					low = minf(low, (cs as CollisionShape3D).global_position.y)
		var root := av.global_position
		var support := -1e9      # the highest thing under the player's own footprint
		for k in 9:
			var at := root + (Vector3.ZERO if k == 8 else Vector3(0.4, 0, 0).rotated(Vector3.UP, TAU * k / 8.0)) + Vector3(0, 0.5, 0)
			if mm.map.raycast(at, Vector3.DOWN, 8.0):
				support = maxf(support, at.y - mm.map.hit_dist)
		var speed := Vector2(c["vel"].x, c["vel"].z).length()
		var kind: String = "climb" if c["mantling"] else ("slide" if c["move_state"] == "sliding" else ("stand" if speed < 0.4 else "walk"))
		if c["move_state"] != "grounded" and c["move_state"] != "sliding" and not c["mantling"]:
			kind = "air"
		if not into.has(id):
			into[id] = []
		into[id].append([stamp, root.y, low, support, kind])

## The collision box under the held bot's footprint, next to the props drawn at the same place.
func _what_is_there() -> void:
	var map: Variant = MatchManager.map
	for i in map.box_id.size():
		var mn := Vector3(map.x0[i], map.y0[i], map.z0[i])
		var mx := Vector3(map.x1[i], map.y1[i], map.z1[i])
		if mx.y > 0.2 and mx.y < 2.0 and AABB(mn, mx - mn).grow(0.45).has_point(Vector3(hold.x, minf(mx.y, 0.5), hold.y)):
			print("HEIGHT box '%s' look %s: %s to %s" % [map.box_id[i], map.box_look[i], mn, mx])
			var zone := AABB(mn, mx - mn).grow(0.6)
			for mmi: MultiMeshInstance3D in find_children("*", "MultiMeshInstance3D", true, false):
				if mmi.multimesh == null or mmi.multimesh.mesh == null:
					continue
				for k in mmi.multimesh.instance_count:
					var bb := mmi.global_transform * mmi.multimesh.get_instance_transform(k) * mmi.multimesh.mesh.get_aabb()
					if zone.encloses(bb) and bb.size.y > 0.5:
						print("HEIGHT   drawn %s: %s to %s" % [mmi.name, bb.position, bb.end])

func _report() -> void:
	var rows := {}
	for id: String in back:
		var l: Array = live.get(id, [])
		var i := 0
		for r: Array in back[id]:
			while i < l.size() - 2 and l[i + 1][0] <= r[0]:
				i += 1
			var a: Array = l[i]
			var b: Array = l[mini(i + 1, l.size() - 1)]
			if absf(a[0] - r[0]) > 6.0 or a[4] != r[4]:
				continue
			var y := lerpf(a[1], b[1], clampf(inverse_lerp(a[0], b[0], r[0]), 0.0, 1.0)) if b[0] > a[0] else float(a[1])
			if not rows.has(r[4]):
				rows[r[4]] = {"root": [], "live_foot": [], "back_foot": [], "over": []}
			rows[r[4]]["root"].append(absf(r[1] - y))
			rows[r[4]]["live_foot"].append(a[2] - a[1])
			rows[r[4]]["back_foot"].append(r[2] - r[1])
			rows[r[4]]["over"].append(r[1] - r[3])
	for kind: String in rows:
		var d: Dictionary = rows[kind]
		for k: String in d:
			(d[k] as Array).sort()
		var m := func(k: String, q: float) -> float: return d[k][int((d[k].size() - 1) * q)]
		print("HEIGHT %-5s %4d samples: replay root against live: median %.3f, 95%% %.3f, worst %.3f m | lowest limb over the root: live %.3f, replay %.3f m | root over what it stands on: median %.3f, 95%% %.3f m" % [
			kind, d["root"].size(), m.call("root", 0.5), m.call("root", 0.95), m.call("root", 1.0), m.call("live_foot", 0.5), m.call("back_foot", 0.5), m.call("over", 0.5), m.call("over", 0.95)])
	if held != "":
		_what_is_there()
		var last := ""
		for r: Array in live[held]:
			var now := "%s, root %.2f, support under the footprint %.2f" % [r[4], r[1], r[3]]
			if now.get_slice(",", 0) != last.get_slice(",", 0) or absf(float(r[1]) - float(last.get_slice("root ", 1))) > 0.4:
				print("HEIGHT held at t %.2f: %s" % [(r[0] - live[held][0][0]) / 60.0, now])
				last = now
	print("HEIGHT_DONE")
