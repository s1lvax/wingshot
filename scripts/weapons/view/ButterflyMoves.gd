class_name ButterflyMoves
extends KnifeMoves

## The balisong. The arms, the clock, the strikes and the breaking off of a move are KnifeMoves'; what the knife does
## in the hand is here. The safe rail is the knife's own frame and is what the hand holds. The blade folds over its back
## (fold: 0 = open, 180 = shut) and the bite rail goes round the other pin (bite, its angle to the safe rail: 0 = home,
## 360 = shut), both only ever outward. Hand space: fingers -Y, the back of the hand +X, the thumb's side -Z.
##   seat   what carries the knife: a grip, or a finger it turns on (spin, degrees; + = from the little finger over the
##          fingertips to the thumb and back over the wrist)
##   curl   the fingers. Nothing is swept through them: before the bite rail comes round on their side they lie open and
##          the thumb holds the knife, before the blade comes round over the wrist they hold it and the thumb is out of its way
##   orbit  metres the wrist circles with the spin, ahead of it: that is what drives it
##   pop    metres the knife leaves the hand
## The inherited off/saw/cut poses still hold the bomb kit's own Karambit.
const SAFE := Vector3(0, 0.0073, -0.068)
const BITE := Vector3(0, -0.0073, -0.068)
# [where it lies in the hand, how far it is turned in it], or [the finger, how far in from its tip, the point of the
# knife that rides on it]. fist: across the palm; stab: from the heel of the hand to the index, in line with the arm;
# hold: the safe rail alone in the four fingers
const SEATS := {
	"fist": [Vector3(-.0145, -.019, .011), 0.0],
	"stab": [Vector3(-.012, -.0242, .0213), -32.0],
	"hold": [Vector3(-.024, -.034, .011), 0.0],
	"index": ["index", .008, Vector3(0, -.0112, -.0672)],
	"thumb": ["thumb", .016, Vector3(0, .0270, -.0545)],
}
# thumb, index, middle, ring, little finger, the thumb's swing
const CURLS := {
	"fist": [8,52,70, 64,54,66, 68,58,65, 62,60,66, 42,56,27, 36],
	"ease": [8,46,62, 38,42,60, 48,60,60, 50,62,60, 42,52,40, 34],
	"stab": [26,56,72, 21,31,66, 36,67,66, 46,68,66, 48,54,61, 32],
	"clamp": [8,52,70, -8,8,6, -8,10,8, -7,12,9, -6,14,10, 36],
	"hold": [-20,-10,0, 69,29,64, 66,45,63, 63,40,66, 54,27,15],
	"catch": [-28,-5,-8, 69,29,64, 66,45,63, 63,40,66, 54,27,15, 65],
	"thumb": [-28,-5,-8, -8,8,6, -8,10,8, -7,12,9, -6,14,10, 65],
	"loose": [-28,-5,-8, 6,14,8, 12,20,12, 16,26,15, 18,30,18, 65],
	"point": [-25,-10,0, 55,3,3, -8,10,8, -7,12,9, -6,14,10],
	"claw": [-25,-10,0, 55,3,3, 0,100,62, 0,100,62, 0,100,62],
	"index": [-25,-10,0, 55,3,3, 88,100,62, 90,100,62, 92,100,62],
}
# Right fist, forearm direction, roll, cock and flex (see hold()). Left-hand poses come from the shared empty-hand
# vocabulary.
const POSES := {
	"rest": [Vector3(.144,-.149,-.419), Vector3(.26,-.46,.86), -53, 6, 12],
	"low": [Vector3(.17,-.30,-.36), Vector3(.26,-.46,.86), 40, -16, 0],
	"flick": [Vector3(.105,-.13,-.43), Vector3(.26,-.46,.86), 36, -8, 4],
	"open": [Vector3(.10,-.10,-.44), Vector3(.26,-.46,.86), 22, 14, 0],
	"shut": [Vector3(.112,-.12,-.435), Vector3(.26,-.46,.86), -14, 20, 2],
	"give": [Vector3(.13,-.165,-.415), Vector3(.30,-.46,.87), -48, 13, 9],
	"palm": [Vector3(.10,-.115,-.42), Vector3(.26,-.46,.86), 32, 14, 0],
	"palm_out": [Vector3(.088,-.095,-.42), Vector3(.26,-.46,.86), 38, -14, 0],
	"over": [Vector3(.078,-.112,-.42), Vector3(.30,-.60,.74), 18, 8, -16],
	"under_it": [Vector3(.060,-.128,-.43), Vector3(.30,-.60,.74), 24, -2, -12],
	"meet": [Vector3(.082,-.098,-.42), Vector3(.28,-.52,.80), 36, -12, 0],
	"palm_in": [Vector3(.10,-.112,-.425), Vector3(.26,-.46,.86), 26, 18, 0],
	"wrist": [Vector3(.062,-.090,-.42), Vector3(.30,-.74,.60), 34, -4, 0],
	"wrist_by": [Vector3(.052,-.078,-.42), Vector3(.30,-.78,.55), 40, -20, 0],
	"tray": [Vector3(.070,-.135,-.43), Vector3(.35,-.30,.89), 62, 6, -10],
	"tray_by": [Vector3(.080,-.118,-.42), Vector3(.32,-.40,.86), 48, -14, 0],
	"ring": [Vector3(.074,-.112,-.42), Vector3(.40,-.55,.73), 46, 0, -26],
	"ring_by": [Vector3(.056,-.100,-.43), Vector3(.40,-.60,.69), 36, 0, -24],
	"hop": [Vector3(.070,-.124,-.42), Vector3(.34,-.50,.80), 40, -8, -8],
	"show": [Vector3(.088,-.094,-.402), Vector3(.36,-.44,.85), -90, 12, 15],
	"tilt": [Vector3(.080,-.086,-.410), Vector3(.40,-.46,.79), -117, 9, 12],
	"flip": [Vector3(.078,-.098,-.415), Vector3(.50,-.40,.77), -70, 13, 9],
	"wind": [Vector3(.234,-.048,-.339), Vector3(.08,-.8,.61), -12, 18, 8],
	"across": [Vector3(.047,-.054,-.514), Vector3(.47,-.61,.64), -64, 15, 11],
	"left": [Vector3(-.133,-.15,-.436), Vector3(.89,-.29,.43), -91, 4, 8],
	"under": [Vector3(-.055,-.165,-.42), Vector3(.70,-.25,.67), -70, 14, 10],
	"rise": [Vector3(.054,-.12,-.519), Vector3(.47,-.61,.64), -17, 27, 4],
	"high": [Vector3(.175,.005,-.43), Vector3(.22,-.69,.67), 14, 17, 6],
	"chop": [Vector3(.085,-.040,-.53), Vector3(.38,-.46,.80), -46, -14, 4],
	"through": [Vector3(.03,-.10,-.52), Vector3(.46,-.36,.81), -82, -18, 6],
	"down": [Vector3(-.045,-.160,-.46), Vector3(.58,-.24,.78), -108, -8, 10],
	"recover": [Vector3(.165,-.03,-.43), Vector3(.2,-.68,.70), 2, 14, 6],
	"chamber": [Vector3(.205,-.145,-.33), Vector3(.22,-.50,.84), -92, -30, 0],
	"drawn": [Vector3(.222,-.135,-.30), Vector3(.22,-.52,.82), -101, -38, 0],
	"point": [Vector3(.105,-.098,-.52), Vector3(.15,-.45,.88), -84, -30, 0],
	"deep": [Vector3(.088,-.088,-.575), Vector3(.14,-.42,.90), -80, -28, 0],
	"run": [Vector3(.168,-.170,-.429), Vector3(.31,-.42,.85), -60, -8, 10],
	"slide": [Vector3(.140,-.090,-.40), Vector3(.34,-.55,.76), -60, -4, 12],
	"wall_r": [Vector3(.200,-.120,-.42), Vector3(.16,-.52,.84), -52, -6, 10],
}

const MOVES := {
	"draw": {"dur": .50, "mix": 0.0, "stop": .31,
		"R": [[0,"low"],[.10,"flick",1],[.19,"open",1],[.31,"shut",1],[.39,"give"],[.50,"rest"]],
		"L": [[0,"low"],[.39,"rest"]],
		"seat": [[.165,"hold"],[.235,"fist"]],
		"curl": [[.170,"hold"],[.204,"catch"],[.228,"clamp"],[.29,"clamp"],[.345,"fist"]],
		"fold": [[.03,180],[.155,16,1],[.186,0]],
		"bite": [[.03,360],[.155,185,1],[.22,112,1],[.31,0]],
		"do": [[0,"snd","butterfly_draw",-6.0,1.0,0.0,.28],[.186,"snd","butterfly_flip",-13.0],[.31,"snd","butterfly_flip",-5.0]]},
	"light_a": {"dur": .52, "hit": .105, "mix": .055, "kick": Vector3(-.7,2.4,.8),
		"R": [[0,"wind"],[.045,"wind"],[.105,"across",1],[.20,"left"],[.32,"under"],[.52,"rest"]],
		"L": [[0,"guard"],[.18,"tuck"],[.32,"tuck"],[.52,"rest"]]},
	"light_b": {"dur": .52, "hit": .125, "mix": .064, "kick": Vector3(2.1,-1.2,-.7),
		"R": [[0,"under"],[.06,"under"],[.125,"rise",1],[.21,"high"],[.30,"recover"],[.52,"rest"]],
		"L": [[0,"tuck"],[.18,"flung"],[.42,"rest"]]},
	"light_c": {"dur": .54, "hit": .115, "mix": .06, "kick": Vector3(-2.6,.6,.7),
		"R": [[0,"high"],[.055,"high"],[.115,"chop",1],[.15,"through",1],[.21,"down"],[.36,"give"],[.54,"rest"]],
		"L": [[0,"guard"],[.2,"flung"],[.45,"rest"]]},
	"heavy": {"dur": .99, "hit": .355, "mix": .08, "kick": Vector3(-3.2,.9,.2),
		"R": [[0,"rest"],[.19,"chamber",1],[.285,"drawn"],[.355,"point",1],[.403,"deep"],[.49,"deep"],[.68,"give",1],[.99,"rest"]],
		"L": [[0,"rest"],[.23,"guard"],[.4,"flung"],[.63,"tuck"],[.99,"rest"]],
		"seat": [[.14,"fist"],[.26,"stab"],[.56,"stab"],[.74,"fist"]], "curl": [[.14,"fist"],[.20,"ease"],[.26,"stab"],[.56,"stab"],[.65,"ease"],[.74,"fist"]],
		"eye": {"p": [[0,0],[.25,1.2],[.4,-2.0],[.66,.6],[.98,0]]}},
	"inspect_a": {"dur": 3.2, "mix": .125, "stops": [1.21,1.70,2.35,2.64],
		"R": [[0,"rest"],[.15,"palm"],[.30,"palm_out",1],[.52,"over",1],[.76,"under_it",1],[1.0,"meet",1],[1.20,"palm_in"],[1.42,"wrist",1],[1.70,"wrist_by"],[1.92,"tray",1],[2.2,"tray"],[2.36,"tray_by"],[2.52,"open",1],[2.64,"shut",1],[2.72,"give"],[2.85,"show"],[2.96,"tilt"],[3.2,"rest"]],
		"L": [[0,"rest"],[.4,"low"],[2.86,"low"],[3.2,"rest"]],
		"seat": [[.27,"fist"],[.35,"hold"],[.50,"hold"],[.62,"thumb"],[.90,"thumb"],[1.0,"hold"],[1.07,"hold"],[1.15,"fist"],[1.45,"fist"],[1.52,"hold"],[1.82,"hold"],[1.93,"index"],[2.16,"index"],[2.26,"hold"],[2.52,"hold"],[2.59,"fist"]],
		"curl": [[.08,"fist"],[.17,"clamp"],[.28,"clamp"],[.36,"catch"],[.47,"catch"],[.55,"thumb"],[.66,"loose"],[.86,"loose"],[.95,"thumb"],[1.01,"catch"],[1.045,"catch"],[1.11,"clamp"],[1.19,"clamp"],[1.25,"fist"],
			[1.30,"fist"],[1.38,"clamp"],[1.45,"clamp"],[1.50,"catch"],[1.55,"hold"],[1.82,"hold"],[1.90,"point"],[1.98,"claw"],[2.08,"claw"],[2.15,"point"],[2.26,"hold"],[2.505,"hold"],[2.535,"catch"],[2.575,"clamp"],[2.63,"clamp"],[2.68,"fist"]],
		"fold": [[.34,0],[.50,80],[.62,72],[.75,77],[.88,73],[1.0,79],[1.09,0],[1.51,0],[1.70,180],[1.76,180],[1.88,60],[2.22,60],[2.35,180],[2.39,180],[2.52,0]],
		"bite": [[.14,0],[.30,150],[.50,190],[.62,150],[.76,185],[.90,150],[1.0,172],[1.09,112,1],[1.21,0],[1.36,0],[1.50,150],[1.70,360],[1.76,360],[1.88,125],[2.22,125],[2.35,360],[2.39,360],[2.50,178,1],[2.56,112,1],[2.64,0]],
		"spin": [[.48,0],[.60,50,1],[.88,316,1],[.99,360],[1.86,360],[2.24,720]],
		"orbit": [[.48,0],[.62,.010],[.86,.010],[1.0,0],[1.86,0],[1.98,.008],[2.12,.008],[2.24,0]],
		"do": [[.30,"snd","butterfly_flip",-11.0],[1.21,"snd","butterfly_flip",-6.0],[1.70,"snd","butterfly_flip",-7.0],[2.35,"snd","butterfly_flip",-7.0],[2.64,"snd","butterfly_flip",-5.0]]},
	"inspect_b": {"dur": 3.12, "mix": .11, "stops": [2.42],
		"R": [[0,"rest"],[.15,"palm"],[.29,"palm_out",1],[.52,"ring"],[1.25,"ring_by"],[1.92,"ring"],[2.08,"hop"],[2.20,"meet"],[2.42,"shut",1],[2.51,"give"],[2.68,"show"],[2.84,"tilt"],[3.12,"rest"]],
		"L": [[0,"rest"],[.31,"low"],[2.78,"low"],[3.12,"rest"]],
		"seat": [[.24,"fist"],[.40,"index"],[2.0,"index"],[2.09,"hold"],[2.23,"hold"],[2.31,"fist"]],
		"curl": [[.06,"fist"],[.15,"clamp"],[.205,"clamp"],[.245,"thumb"],[.28,"thumb"],[.34,"point"],[.42,"claw"],[.52,"index"],[1.86,"index"],[1.94,"claw"],[2.01,"point"],[2.15,"point"],[2.21,"hold"],[2.225,"hold"],[2.262,"catch"],[2.315,"clamp"],[2.395,"clamp"],[2.455,"fist"]],
		"fold": [[.265,0],[.41,60],[2.06,60],[2.18,0]],
		"bite": [[.12,0],[.28,130],[.44,120],[2.19,120],[2.30,108,1],[2.42,0]],
		"spin": [[.34,0],[.60,130,1],[1.88,970,1],[2.14,1080]],
		"orbit": [[.36,0],[.6,.012],[1.84,.012],[2.04,0]],
		"pop": [[1.98,0],[2.075,.06],[2.17,0]],
		"do": [[.28,"snd","butterfly_flip",-10.0],[2.19,"snd","butterfly_flip",-14.0],[2.42,"snd","butterfly_flip",-5.0]]},
	"idle_a": {"dur": 1.2, "R": [[0,"rest"],[.30,"flip"],[.74,"give"],[1.2,"rest"]], "L": [[0,"rest"],[.34,"run"],[.62,"run"],[1.2,"rest"]],
		"curl": [[.10,"fist"],[.24,"clamp"],[.66,"clamp"],[.76,"fist"]],
		"bite": [[.20,0],[.44,138],[.50,138],[.70,0]], "do": [[.70,"snd","butterfly_flip",-14.0]]},
	"idle_b": {"dur": 1.94, "R": [[0,"rest"],[.56,"show",1],[1.08,"tilt"],[1.94,"rest"]], "L": [[0,"rest"],[.5,"run"],[1.25,"run"],[1.94,"rest"]]},
}

var _blade: Node3D
var _safe: Node3D
var _bite: Node3D
var _curls: Dictionary = {}                         # CURLS in radians
var _held: Array = []                               # the hold on screen: [pivot in the hand, turn of the pins, the knife's point there, fingers, spin, fold, bite, 1 = on a finger]
var _held_from: Array = []                          # what it was when the move changed
var _regrip := 1.0                                  # the hand takes longer than the arm to get from one to the other
var _loose := 0.0                                   # 1 = it was not in the fist then
var _cancel_requested := false

func _begin(name: String) -> void:
	super._begin(name)
	_clip = MOVES.get(name, CLIPS[name])
	_blend_dur = maxf(.001, _clip.get("mix", .1))
	if _blend_dur < .01:                                     # (it comes out of the pocket as it is)
		_regrip = 1.0
	_cancel_requested = false

func _blend_from_here(seconds: float) -> void:
	super._blend_from_here(seconds)
	if _held.is_empty():
		return
	_held_from = _held
	_held_from[4] = wrapf(_held[4], -180.0, 180.0)
	_regrip = 0.0
	_loose = clampf((absf(_held[4]) + _held[5] + _held[6]) / 30.0, 0.0, 1.0)

func _fist(rig: ViewmodelRig, name: String) -> Array:
	if not POSES.has(name):
		return super._fist(rig, name)
	var p: Array = POSES[name]
	var q := hold(p[1], p[2], p[3], p[4])
	return [p[0], q, (p[0] as Vector3) + q * _wrist + (p[1] as Vector3).normalized() * FORE]

func _keys(rig: ViewmodelRig, name: String, side: String) -> Array:
	if not MOVES.has(name):
		return super._keys(rig, name, side)
	var id := name + side
	if not _tracks.has(id):
		var out: Array = []
		for k: Array in MOVES[name].get(side, [[0, "rest"]]):
			var p := _fist(rig, k[1]) if side == "R" else _free(rig, k[1])
			if not out.is_empty() and (out[-1][1][1] as Quaternion).dot(p[1]) < 0:
				p[1] = -(p[1] as Quaternion)
			out.append([float(k[0]), p, k.size() > 2])
		_tracks[id] = out
	return _tracks[id]

# The controller may send its cancel before the rig knows this tick's stride.
func cut(what: String) -> void:
	if what == "inspect":
		_cancel_requested = true
	elif not _seen.is_empty():
		super.cut(what)

func update(rig: ViewmodelRig, delta: float) -> void:
	if not is_instance_valid(_blade) or not rig._model.is_ancestor_of(_blade):
		_blade = rig._model.find_child("blade", true, false)
		_safe = rig._model.find_child("handle_safe", true, false)
		_bite = rig._model.find_child("handle_bite", true, false)
	if _curls.is_empty():
		for k: String in CURLS:
			_curls[k] = HandRig.curl_deg(CURLS[k])
	if _cancel_requested and not rig._running and not _seen.is_empty():
		super.cut("inspect")
	_cancel_requested = false
	# Sprint input is normally filtered before trigger_inspect. Only the local
	# player's live camera may pick up the key here, never a replay or a menu.
	if rig._running and move in ["", "idle_a", "idle_b"] and Input.is_action_just_pressed("inspect") \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and rig._own_cam() == rig._world_cam \
			and is_instance_valid(rig._world_cam) and MatchManager.watched_id == "":
		start(rig, "inspect")
	var hit_before := _bitten
	_regrip = minf(1.0, _regrip + delta / maxf(.12, _blend_dur * 1.8))
	super.update(rig, delta)
	if hit_before < 0 and _bitten >= 0:
		rig._play("butterfly_hit", -8.0)

# ---- the hold ----------------------------------------------------------------------------------------------------

# where a track of names stands: [the one before, the one after, how far between them]
static func _between(keys: Array, t: float) -> Array:
	var i := 0
	while i < keys.size() and float(keys[i][0]) <= t:
		i += 1
	var a: Array = keys[maxi(i - 1, 0)]
	var b: Array = keys[mini(i, keys.size() - 1)]
	return [a[1], b[1], clampf(inverse_lerp(a[0], b[0], t), 0.0, 1.0) if b[0] > a[0] else 0.0]

# A seat as [pivot in the hand, turn of the pins, the knife's point there]. A grip can be seen as turning about any point;
# on the way to or from a finger it is the one where that finger goes through the knife's plane
func _seat(rig: ViewmodelRig, name: String, other: String, curl: PackedFloat32Array) -> Array:
	var s: Array = SEATS[name]
	if s[0] is String:
		var f := HandRig.FINGERS.find(s[0])
		var pts: Array = rig._right.finger_points(s[0], curl[f * 3], curl[f * 3 + 1], curl[f * 3 + 2], curl[HandRig.SWING + f])[0]
		var x := ((pts[1] as Vector3) - (pts[3] as Vector3)).normalized()
		var z := Vector3.BACK.slide(x).normalized()
		return [(pts[3] as Vector3) + x * float(s[1]), Basis(x, z.cross(x), z).get_rotation_quaternion(), s[2]]
	var place: Vector3 = s[0]
	var turn := Quaternion(Vector3.RIGHT, deg_to_rad(s[1]))
	var at := place + turn * SAFE
	if SEATS[other][0] is String:
		var o := _seat(rig, other, name, _curls[other])
		var x := Basis(o[1] as Quaternion).x
		at = (o[0] as Vector3) + x * ((place.x - (o[0] as Vector3).x) / x.x)
	return [at, turn, turn.inverse() * (at - place)]

func _hold_now(rig: ViewmodelRig) -> Array:
	var c := _clip if move != "" else {}
	var k := _between(c.get("curl", [[0, "fist"]]), _t)
	var one: PackedFloat32Array = _curls[k[0]]
	var two: PackedFloat32Array = _curls[k[1]]
	var curl := one.duplicate()
	for f in 5:                                              # they open from the little finger and close from the index
		var late := 0.0 if f == 0 else (f - 1 if two[7] > one[7] else 4 - f) / 3.0
		var w := smoothstep(0.0, 1.0, float(k[2]) * 1.35 - 0.35 * late)
		for j: int in [f * 3, f * 3 + 1, f * 3 + 2, HandRig.SWING + f]:
			curl[j] = lerpf(one[j], two[j], w)
	var s := _between(c.get("seat", [[0, "fist"]]), _t)
	var a := _seat(rig, s[0], s[1], curl)
	var out := _mix(a, _seat(rig, s[1], s[0], curl), smoothstep(0.0, 1.0, s[2])) if s[0] != s[1] else a.duplicate()
	if c.has("pop"):                                         # (off the end of the finger first, then up)
		var up := ViewClip.ev(c["pop"], _t)
		out[0] = (out[0] as Vector3) + Vector3(-up, -12.0 * up * up, 0.0)
	out.append(curl)
	for track: String in ["spin", "fold", "bite"]:
		out.append(ViewClip.ev(c[track], _t) if c.has(track) else 0.0)
	out.append(lerpf(float(SEATS[s[0]][0] is String), float(SEATS[s[1]][0] is String), smoothstep(0.0, 1.0, s[2])))
	return out

# From the hold a move was broken off in to that of the next. A knife that is not in the fist is let go of and caught:
# the fingers open, it turns home in front of the palm, comes down in the hand, and they shut on it.
func _recatch(rig: ViewmodelRig, to: Array) -> Array:
	var u := _regrip
	var from := _held_from
	var a: PackedFloat32Array = from[3]
	var b: PackedFloat32Array = to[3]
	var even := smoothstep(0.0, 1.0, u)
	var turned := lerpf(even, smoothstep(0.0, 0.7, u), _loose)
	var down := lerpf(even, smoothstep(0.62, 0.88, u), _loose)
	# both holds are seen as turning about the point the old one turned about
	var turn := Basis(to[1] as Quaternion) * Basis(Vector3.RIGHT, deg_to_rad(to[4]))
	var place := (to[0] as Vector3) + turn * ((from[2] as Vector3) - (to[2] as Vector3))
	var pins := (from[1] as Quaternion).slerp(to[1], turned)
	# out along the finger it was on until that is clear of it, or just off the palm if no thumb holds it there
	var free: float = _loose * clampf((b[1] - a[1]) / 0.6, 0.0, 1.0)
	var tip: Vector3 = rig._right.finger_points("thumb", a[0], a[1], a[2], a[HandRig.SWING])[0][3] if a[HandRig.SWING] > 0.5 else rig._right.finger_points("index", a[3], a[4], a[5])[0][3]
	var reach := 0.03 + maxf(0.0, ((from[1] as Quaternion) * Vector3.LEFT).dot(tip - (from[0] as Vector3)))
	var off := lerpf(0.016 * free * smoothstep(0.1, 0.35, u), reach * _loose * smoothstep(0.0, 0.2, u), from[7]) * (1.0 - smoothstep(0.6, 0.88, u))
	var curl := HandRig.blend_curl(a, b, even)
	var flat: PackedFloat32Array = _curls["thumb"]
	var after := 0.5 * (1.0 - clampf(a[HandRig.SWING] / 0.7, 0.0, 1.0))         # (a thumb that lies back lets the blade pass first)
	for i in curl.size():
		if i < 3 or i == HandRig.SWING:
			curl[i] = lerpf(lerpf(a[i], b[i], down), lerpf(lerpf(a[i], flat[i], smoothstep(after, after + 0.2, u)), b[i], smoothstep(0.78, 1.0, u)), free)
		else:
			curl[i] = lerpf(curl[i], lerpf(lerpf(a[i], flat[i], smoothstep(0.11 * float(from[7]), 0.32, u)), b[i], smoothstep(0.76, 1.0, u)), _loose)
	return [(from[0] as Vector3).lerp(place, down) + pins * Vector3.LEFT * off, pins, from[2], curl,
		lerpf(from[4], to[4], turned), lerpf(from[5], to[5], turned), lerpf(from[6], to[6], turned), float(from[7]) * (1.0 - down)]

func _apply(rig: ViewmodelRig, p: Dictionary) -> void:
	_held = _hold_now(rig)
	if _regrip < 1.0:
		_held = _recatch(rig, _held)
	var hand := Transform3D(Basis(p["R"][1] as Quaternion), (p["R"][0] as Vector3) - _hip)
	if _clip.has("orbit") and move != "":
		var a := deg_to_rad(_held[4]) + 1.9
		var amp := ViewClip.ev(_clip["orbit"], _t)
		hand = hand * Transform3D(Basis(Vector3.RIGHT, -sin(a) * amp * 5.0), Vector3(0, -cos(a), sin(a)) * amp)
	rig._right.apply(hand, _held[3], (p["R"][2] as Vector3) - _hip)
	rig._seen["R"] = [hand, _held[3], p["R"][2]]
	var left := Transform3D(Basis(p["L"][1] as Quaternion), ((p["L"][0] as Vector3) - _hip) * FLIP)
	rig._left.apply(left, p["L"][3], (p["L"][2] as Vector3) - _hip)
	rig._seen["L"] = [left, p["L"][3], p["L"][2]]

	var turn := Basis(_held[1] as Quaternion) * Basis(Vector3.RIGHT, deg_to_rad(_held[4]))
	rig._model.transform = hand * Transform3D(turn, (_held[0] as Vector3) - turn * (_held[2] as Vector3))
	# the blade goes round the safe pin and takes the other pin with it
	_blade.rotation.x = deg_to_rad(_held[5])
	_bite.position = SAFE + _blade.basis * (BITE - SAFE)
	_bite.rotation.x = deg_to_rad(_held[6])
