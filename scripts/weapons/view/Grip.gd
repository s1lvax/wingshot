class_name Grip
extends RefCounted

# A hand on a weapon, from a few plain words about it. The hand is laid with its fingers along `f` and its back facing
# `b`, the hollow of the palm (or, with `by`: "pinch", the gap between thumb and index) at `at`; it is then pushed
# palm first until the glove touches, and the fingers close until each of their bones does.
#
# All of it in the weapon's own space as the player sees it (x right, y up, -z to the muzzle), for either hand:
#   at, f, b                       see above
#   by       "palm" | "pinch" | "index" (the tip of that finger, bent as `curl` has it)
#   press    metres the glove gives when it is pushed on (default 1.5 mm); null = stay at `at`
#   curl     15 or 20 angles in degrees (see HandRig); without it the fingers close on the weapon by themselves
#   open     fingers that keep fixed angles: {"thumb": [a, b, c]}
#   side     degrees each finger is swung sideways at its root: {"thumb": 30.0}
#   index_to a point the pad of the index finger lies on
#   pad      how far the fingers stay off the surface, metres
#   ease_off 0..1: how far closed fingers relax again afterwards
#   cam      the pose is in the camera's space instead (a hand off the weapon)
#   on       the moving part the hand holds ("mag", "bolt"): it goes along with it
#   turn     0..1, how much of the part's turning the wrist follows (without it: all)
#   about    with `turn`: the point the hand stays on while it turns less than the part, a bolt's knob (without it: the palm's own place)
#   swing    a table of swings with the stride (ViewClip.wave), for a hand in the eye's space
#   elbow    where the elbow is, camera space (without it: where an arm would have it)
#   held     the hand is on what both hands hold, the bomb: it goes along with it
# or, for one that is another of the weapon's holds but for a detail (ViewmodelRig._build_poses):
#   like     that hold;  fingers  {"pinky": [a, b, c]} bent another way;  by  metres it is off to a side

const HOLDS_DIR := "res://assets/models/hands/"          # holds.json and any holds_*.json, laid by measurement: tools/blender/fit_grip.py
const PINCH := Vector3(-0.036, -0.066, -0.040)          # between the pads of thumb and index, half closed (hand space)

static var _holds: Dictionary = {}

# the holds measured for one weapon: name -> spec
static func holds(weapon_id: String) -> Dictionary:
	if _holds.is_empty():
		for file in DirAccess.get_files_at(HOLDS_DIR):
			if file.begins_with("holds") and file.ends_with(".json"):
				_holds.merge(JSON.parse_string(FileAccess.get_file_as_string(HOLDS_DIR + file)))
		for w: String in _holds:
			for n: String in _holds[w]:
				var row: Dictionary = _holds[w][n]
				for k: String in ["at", "f", "b", "elbow", "about"]:
					if row.has(k):
						row[k] = HandRig.v3(row[k])
				row["press"] = null
	return _holds.get(weapon_id, {})

static func make(arm: HandRig, mesh: TriangleMesh, s: Dictionary) -> Dictionary:
	var m := Vector3(-1, 1, 1) if arm.mirrored else Vector3.ONE
	var y := -(s["f"] as Vector3).normalized() * m
	var x := ((s["b"] as Vector3) * m).slide(y).normalized()
	var basis := Basis(x, y, x.cross(y))
	var hold: Vector3 = PINCH if s.get("by", "palm") == "pinch" else HandRig.PALM
	if s.get("by", "") == "index":
		var c: Array = s["curl"]
		hold = arm.finger_points("index", deg_to_rad(c[3]), deg_to_rad(c[4]), deg_to_rad(c[5]))[0][3]
	var hand := Transform3D(basis, (s["at"] as Vector3) * m - basis * hold)
	var out := {"cam": s.get("cam", false)}
	if out["cam"]:
		out["elbow"] = KnifeMoves.elbow(hand * arm.forearm_point(0.0), Vector3(0.6, -0.75, 0.2)) * m
	for k: String in ["elbow", "on", "turn", "about", "at", "swing", "held"]:
		if s.has(k):
			out[k] = s[k]
	if mesh != null and not out["cam"] and s.get("press", 0.0015) != null and s.get("by", "palm") == "palm":
		hand.origin += _seat(arm, mesh, hand, -x, float(s.get("press", 0.0015)))
	out["xf"] = hand
	if s.has("curl"):
		out["curl"] = HandRig.curl_deg(s["curl"])
	else:
		out["curl"] = arm.solve_grasp(mesh, hand, s)
		if s.has("ease_off"):
			out["curl"] = HandRig.blend_curl(out["curl"], HandRig.curl_deg([4, 8, 10, 18, 24, 12, 20, 26, 14, 22, 28, 15, 24, 30, 16]), s["ease_off"])
	return out

# How far the hand has to go along `dir` for the glove's palm to lie on the weapon: from well clear, each point of the
# palm is sent ahead to the first thing it meets. The third nearest counts: a stray corner may dent the leather.
static func _seat(arm: HandRig, mesh: TriangleMesh, hand: Transform3D, dir: Vector3, press: float) -> Vector3:
	var clear := dir * -0.07
	var gaps: Array[float] = []
	for p: Dictionary in HandRig.rig()["palm"]:
		if (hand.basis * HandRig.v3(p["out"])).dot(dir) < 0.35:
			continue
		var from := hand * HandRig.v3(p["at"]) + clear
		var hit := WeaponView.seg_hit(mesh, arm._to_mesh(from), arm._to_mesh(from + dir * 0.16))
		if not hit.is_empty():
			gaps.append(arm._to_mesh(hit["position"]).distance_to(from))
	if gaps.is_empty():
		return Vector3.ZERO
	gaps.sort()
	return clear + dir * (gaps[mini(2, gaps.size() - 1)] + press)
