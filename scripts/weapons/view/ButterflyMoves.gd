class_name ButterflyMoves
extends KnifeMoves

## Uses KnifeMoves' two-arm interpolation, interruption blend, strike clock and feedback.
## On this knife phi turns the entire knife, idx and open are the safe and bite pin
## angles (0 = extended, 180 = folded), ripple releases the fingers for a transfer.
## The inherited off/saw/cut poses still hold the bomb kit's own Karambit.
const GRIP := Vector3(-0.016, -0.019, 0.011)
const SAFE := Vector3(0, 0.0073, -0.068)
const BITE := Vector3(0, -0.0073, -0.068)
const RELEASE := [-10, 4, 10, 8, 8, 4, 38, 42, 24, 54, 60, 33, 62, 70, 38]
# Right fist, forearm direction, roll, cock and flex. Left-hand poses come from
# the shared empty-hand vocabulary. A stab needs the point on the forward axis.
const POSES := {
	"rest": [Vector3(.144,-.149,-.419), Vector3(.26,-.46,.86), -53, 6, 12],
	"low": [Vector3(.206,-.385,-.32), Vector3(.28,-.45,.88), -37, 5, 8],
	"throw": [Vector3(.084,-.127,-.483), Vector3(.46,-.38,.83), -28, 12, 4],
	"wait": [Vector3(.103,-.187,-.444), Vector3(.41,-.38,.87), -29, 6, 8],
	"give": [Vector3(.13,-.17,-.41), Vector3(.36,-.45,.89), -55, 9, 9],
	"fan": [Vector3(.105,-.099,-.437), Vector3(.51,-.47,.78), -51, 9, 11],
	"roll": [Vector3(.055,-.095,-.415), Vector3(.56,-.39,.75), -70, 13, 9],
	"finger": [Vector3(.074,-.1,-.402), Vector3(.46,-.27,.85), -24, 3, 10],
	"show": [Vector3(.085,-.092,-.402), Vector3(.36,-.44,.85), -74, 12, 15],
	"run": [Vector3(.174,-.177,-.429), Vector3(.31,-.42,.85), -29, 17, 7],
	"wind": [Vector3(.234,-.048,-.339), Vector3(.08,-.8,.61), -12, 18, 8],
	"across": [Vector3(.047,-.054,-.514), Vector3(.47,-.61,.64), -64, 15, 11],
	"left": [Vector3(-.133,-.15,-.436), Vector3(.89,-.29,.43), -91, 4, 8],
	"under": [Vector3(-.068,-.21,-.396), Vector3(.76,-.2,.65), -45, 28, 9],
	"rise": [Vector3(.054,-.12,-.519), Vector3(.47,-.61,.64), -17, 27, 4],
	"high": [Vector3(.199,.016,-.423), Vector3(.22,-.69,.67), 14, 17, 6],
	"chop": [Vector3(.057,-.04,-.54), Vector3(.46,-.35,.8), -16, 43, 9],
	"down": [Vector3(.026,-.213,-.46), Vector3(.48,-.33,.81), -57, 48, 9],
	"chamber": [Vector3(.196,-.125,-.316), Vector3(.2,-.68,.7), -34, 24, 6],
	"point": [Vector3(.028,-.025,-.587), Vector3(.34,-.77,.54), -11, 51, 8],
	"deep": [Vector3(.012,-.019,-.632), Vector3(.33,-.77,.53), -7, 52, 8],
}

const MOVES := {
	"draw": {"dur": .50, "mix": 0.0, "toss": [.098,.309,.139], "stop": .31,
		"R": [[0,"low"],[.10,"throw",1],[.21,"wait"],[.31,"throw",1],[.38,"give"],[.50,"rest"]],
		"L": [[0,"low"],[.39,"rest"]],
		"phi": [[0,-24],[.098,0,1],[.2,175,1],[.309,360,1],[.365,368],[.5,360]],
		"idx": [[0,180],[.09,163,1],[.197,76,1],[.29,0]],
		"open": [[0,180],[.07,65,1],[.14,12],[.196,44],[.307,0]],
		"ripple": [[0,0],[.065,0],[.121,1],[.265,1],[.333,0]]},
	"light_a": {"dur": .52, "hit": .105, "mix": .055, "kick": Vector3(-.7,2.4,.8),
		"R": [[0,"wind"],[.045,"wind"],[.105,"across",1],[.20,"left"],[.32,"under"],[.52,"rest"]],
		"L": [[0,"guard"],[.18,"tuck"],[.32,"tuck"],[.52,"rest"]]},
	"light_b": {"dur": .52, "hit": .125, "mix": .064, "kick": Vector3(2.1,-1.2,-.7),
		"R": [[0,"under"],[.06,"under"],[.125,"rise",1],[.217,"high"],[.31,"wind"],[.52,"rest"]],
		"L": [[0,"tuck"],[.18,"flung"],[.42,"rest"]]},
	"light_c": {"dur": .54, "hit": .115, "mix": .06, "kick": Vector3(-2.6,.6,.7),
		"R": [[0,"high"],[.055,"high"],[.115,"chop",1],[.203,"down"],[.32,"give"],[.54,"rest"]],
		"L": [[0,"guard"],[.2,"flung"],[.45,"rest"]]},
	"heavy": {"dur": .99, "hit": .355, "mix": .08, "kick": Vector3(-3.2,.9,.2),
		"R": [[0,"rest"],[.22,"chamber"],[.28,"chamber"],[.355,"point",1],[.403,"deep"],[.51,"deep"],[.66,"give",1],[.78,"fan"],[.99,"rest"]],
		"L": [[0,"rest"],[.23,"guard"],[.4,"flung"],[.63,"tuck"],[.99,"rest"]],
		"eye": {"p": [[0,0],[.25,1.2],[.4,-2.0],[.66,.6],[.98,0]]}},
	# The safe handle stays between thumb and finger for the first scissor.
	# Let the two halves fan out, roll through, close, then kick back open.
	"inspect_a": {"dur": 2.92, "mix": .125, "stops": [.56,1.45,2.17],
		"R": [[0,"rest"],[.27,"fan",1],[.52,"roll"],[.86,"finger",1],[1.24,"fan"],[1.53,"roll"],[1.82,"finger",1],[2.17,"show"],[2.54,"show"],[2.92,"rest"]],
		"L": [[0,"rest"],[.4,"low"],[2.29,"low"],[2.92,"rest"]],
		"phi": [[0,0],[.26,-25],[.52,25,1],[.93,350,1],[1.29,680,1],[1.45,720],[1.72,612,1],[2.17,360],[2.92,360]],
		"idx": [[0,0],[.18,0],[.42,72,1],[.56,178],[.78,90],[1.13,58],[1.45,180],[1.79,105,1],[2.17,0]],
		"open": [[0,0],[.13,0],[.32,118,1],[.56,180],[.89,65],[1.12,97,1],[1.45,180],[1.69,28],[1.89,102],[2.17,0]],
		"ripple": [[0,0],[.13,0],[.38,.56],[.56,.36],[.81,.94],[1.23,.9],[1.45,.46],[1.78,.93],[2.18,0]],
		"do": [[.31,"snd","butterfly_flip",-11.0],[.56,"snd","butterfly_flip",-6.0],[1.45,"snd","butterfly_flip",-7.0],[2.17,"snd","butterfly_flip",-5.0]]},
	# Chaplin: index extended, the crotch between the two rails rides the
	# distal joint. Stay in motion through the centre keys for three circuits.
	"inspect_b": {"dur": 3.08, "mix": .11, "stops": [2.41],
		"R": [[0,"rest"],[.29,"fan"],[.58,"finger"],[1.05,"throw",1],[1.51,"finger",1],[1.89,"throw",1],[2.24,"finger"],[2.44,"give"],[2.68,"show"],[3.08,"rest"]],
		"L": [[0,"rest"],[.31,"low"],[2.37,"low"],[3.08,"rest"]],
		"phi": [[0,0],[.28,37],[.61,-98,1],[1.15,-456,1],[1.76,-883,1],[2.12,-1089,1],[2.27,-1110],[2.41,-1080]],
		"idx": [[0,0],[.26,0],[.54,57],[1.11,65],[1.59,54],[2.13,64],[2.41,0]],
		"open": [[0,0],[.18,0],[.365,148],[.59,63],[1.15,55],[1.7,64],[2.17,52],[2.41,0]],
		"ripple": [[0,0],[.18,0],[.52,1],[2.18,1],[2.41,0]],
		"do": [[.35,"snd","butterfly_flip",-10.0],[2.41,"snd","butterfly_flip",-5.0]]},
	"idle_a": {"dur": 1.15, "R": [[0,"rest"],[.39,"fan"],[.74,"give"],[1.15,"rest"]],
		"open": [[0,0],[.22,0],[.44,127],[.72,0]], "do": [[.72,"snd","butterfly_flip",-14.0]]},
	"idle_b": {"dur": 1.94, "R": [[0,"rest"],[.68,"show"],[1.21,"roll"],[1.94,"rest"]]},
}

var _blade: Node3D
var _safe: Node3D
var _bite: Node3D
var _grip_curl := PackedFloat32Array()
var _cancel_requested := false

func _begin(name: String) -> void:
	super._begin(name)
	_clip = MOVES.get(name, CLIPS[name])
	_blend_dur = maxf(.001, _clip.get("mix", .1))
	_cancel_requested = false

func _fist(rig: ViewmodelRig, name: String) -> Array:
	if not POSES.has(name):
		return super._fist(rig, name)
	var p: Array = POSES[name]
	var q := hold(p[1], p[2], p[3], p[4])
	var at: Vector3 = p[0]
	if name in ["point", "deep"]:
		q = Quaternion(q * Vector3.FORWARD, (-at * Vector3(1,1,-1)).normalized()) * q
	return [at, q, elbow(at + q * _wrist, Vector3(.56,-.81,.22))]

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
		_grip_curl = rig._right.solve_grasp(rig._mesh, Transform3D(Basis.IDENTITY, -GRIP), {"pad": -.001})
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
	super.update(rig, delta)
	if hit_before < 0 and _bitten >= 0:
		rig._play("butterfly_hit", -8.0)

func _apply(rig: ViewmodelRig, p: Dictionary) -> void:
	var release := clampf(p["ripple"], 0, 1)
	var fingers := HandRig.blend_curl(_grip_curl, HandRig.curl_deg(RELEASE), release)
	var hand := Transform3D(Basis(p["R"][1] as Quaternion), (p["R"][0] as Vector3) - _hip)
	rig._right.apply(hand, fingers, (p["R"][2] as Vector3) - _hip)
	rig._seen["R"] = [hand, fingers, p["R"][2]]
	var left := Transform3D(Basis(p["L"][1] as Quaternion), ((p["L"][0] as Vector3) - _hip) * FLIP)
	rig._left.apply(left, p["L"][3], (p["L"][2] as Vector3) - _hip)
	rig._seen["L"] = [left, p["L"][3], p["L"][2]]

	var carrier := hand
	if p.has("air"):
		carrier = Transform3D(Basis(p["air"][1] as Quaternion), (p["air"][0] as Vector3) - _hip)
		carrier.origin.y += float(p["toss"])
	var pts: Array = rig._right.finger_points("index", fingers[3], fingers[4], fingers[5])[0]
	var axis := ((pts[2] as Vector3) - (pts[1] as Vector3)).normalized()
	var upright := Vector3.BACK.slide(axis).normalized()
	var turn := Basis.IDENTITY.slerp(Basis(axis, upright.cross(axis), upright), release)
	turn *= Basis(Vector3.RIGHT, deg_to_rad(p["phi"]))
	var on_pin := SAFE + Vector3(0, -.0073, .021)
	var around: Vector3 = (pts[1] as Vector3).lerp(pts[2], .67)
	var grip := GRIP.lerp(around, release) - turn * (on_pin * release)
	rig._model.transform = carrier * Transform3D(turn, grip)

	# Sibling meshes: rotate the blade around the safe pin and carry the other
	# pin with it. The opposite rail counter-rotates independently on that pin.
	var fold := deg_to_rad(clampf(p["idx"], 0, 180))
	var blade_turn := fold * (1.0 - release)
	_blade.rotation.x = blade_turn
	_safe.rotation.x = blade_turn - fold
	_bite.position = SAFE + _blade.basis * (BITE - SAFE)
	_bite.rotation.x = blade_turn + deg_to_rad(clampf(p["open"], 0, 180))
