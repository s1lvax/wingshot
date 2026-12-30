class_name AvatarHolds
extends RefCounted
## How each weapon is held, carried, worked and put away by a body. What belongs to one weapon stands together, so its
## character is read and tuned in one place; AvatarArms moves between these.

## The numbers of a hold.
enum { SIDE, HIGH, AHEAD,  ## where the trigger hand is from the right shoulder, metres, as the chest is turned: to the right, up, ahead
	RAISE, LEFT, TIP,      ## the muzzle raised, the muzzle turned to the left, the top tipped to the left; degrees
	BLADE,                 ## the chest turned to the right under it while the head stays on the aim; degrees
	LEVEL,                 ## 0 it follows the look up and down, 1 it stays level
	FORE,                  ## where the left hand is, metres ahead of the trigger hand; 0 where the model has it
	SEAT,                  ## 1 the butt is in the shoulder and SIDE, HIGH and AHEAD follow from that
	ONE }                  ## 1 it hangs in the right hand alone and goes with that arm
const COUNT := 11

# `up` ready to fire, `ready` standing, `run`, `sprint`, `work` being reloaded (its own moves turn it from there). Five numbers instead of nine:
# the butt is in the shoulder, and only RAISE, LEFT, TIP, BLADE and FORE are given.
#   aim     chest turned to the right behind the sight, head laid on the stock (degrees), sight ahead of where the model has the eye (m)
#   stand   the hips turned to the right, leaning ahead (degrees), knees bent more (m)
#   quick   how fast it comes up and goes down again (a second)
#   kick    a shot: back into the shoulder (m), muzzle up, chest turned by it, chest thrown back (degrees), how fast and how damped it settles
#   step    each step of a run moves it: up and down, side to side and as far ahead and back (m), turning, nodding (degrees), how late (parts of a step pair)
#   rail    the kick of a charged shot
#   folds   what is laid back along it while it is put away: part, degrees
#   one     sprinting it hangs in the right hand alone and the left arm swings: "carry" held out, "swing" the arm swings with it
const WEAPONS := {
	# light and quick: low at the shoulder, across the chest on the move, trailed in one hand flat out
	"merlin": {
		"butt": Vector3(0, -0.01, 0.285),
		"up": [-3, 0, 0, 36, 0], "ready": [-40, 14, 8, 26, 0.27],
		"run": [-0.16, -0.19, 0.26, -14, 62, 8, 8, 0.8, 0.24], "sprint": [0.07, -0.31, 0.20, 14, 2, -8, -6, 0.9, 0], "one": "carry",
		"work": [0, 0, 0, 30, 0],
		"aim": [36, 9, 0.0], "stand": [18, 1, 0.0], "quick": [24, 9],
		"kick": [0.030, 3.5, 5, 2, 20, 0.75], "step": [0.024, 0.029, 7, 5, 0.02],
	},
	# short, with its weight behind the hand: muzzle high, close to the body
	"kestrel": {
		"butt": Vector3(0, -0.01, 0.34),
		"up": [-2, 0, 0, 26, 0], "ready": [-0.03, -0.27, 0.25, 38, 10, 6, 12, 0.6, 0],
		"run": [-0.05, -0.18, 0.30, 38, 32, 8, 6, 0.8, 0], "sprint": [-0.10, -0.17, 0.28, 50, 42, 10, 0, 0.95, 0],
		"work": [0, 0, 0, 18, 0],
		"aim": [30, 8, 0.0], "stand": [8, 0, 0.0], "quick": [24, 9],
		"kick": [0.018, 2.2, 3, 1, 27, 0.85], "step": [0.020, 0.022, 5, 7, 0.02],
	},
	# a weight to be hauled about: at the hip, the body leaning back against it, hugged on the run
	"harrier": {
		"butt": Vector3(0, -0.02, 0.325),
		"up": [-2, 0, 0, 44, 0], "ready": [0.04, -0.40, 0.04, 5, 12, -6, 22, 0.8, 0.31],
		"run": [-0.15, -0.20, 0.27, 6, 66, -4, 6, 0.9, 0.29], "sprint": [-0.15, -0.22, 0.27, 20, 68, 6, 0, 1.0, 0.29],
		"work": [-0.02, -0.27, 0.20, 2, 0, 0, 24, 0.9, 0.30],
		"aim": [44, 10, 0.0], "stand": [26, -5, 0.015], "quick": [13, 6],
		"kick": [0.075, 7.5, 14, 8, 10.5, 0.62], "step": [0.057, 0.053, 14, 12, 0.07],
	},
	# the soldier's rifle: muzzle low across the body, up across the chest flat out
	"peregrine": {
		"butt": Vector3(0, -0.02, 0.28),
		"up": [-3, 0, 0, 38, 0], "ready": [-0.14, -0.15, 0.27, -36, 62, 14, 6, 0.5, 0.26],
		"run": [-0.15, -0.17, 0.26, -16, 64, 12, 6, 0.8, 0.26], "sprint": [-0.14, -0.25, 0.26, 30, 62, 16, 0, 1.0, 0.27],
		"work": [0, 0, 0, 30, 0],
		"aim": [38, 9, 0.0], "stand": [14, 0, 0.0], "quick": [19, 8],
		"kick": [0.045, 5, 8, 3.5, 15, 0.70], "step": [0.034, 0.036, 8.5, 7, 0.04],
	},
	# a lever gun, handled like a revolver: loose at the hip, flat out trailed in the right hand
	"acor": {
		"butt": Vector3(0, -0.08, 0.265),
		"up": [-3, 0, 0, 34, 0], "ready": [0.03, -0.37, 0.07, -16, 24, -12, 16, 0.8, 0.30],
		"run": [-0.03, -0.25, 0.20, -26, 36, -8, 8, 0.85, 0.27], "sprint": [0.08, -0.33, 0.16, -20, -4, -14, -8, 0.9, 0], "one": "carry",
		"work": [-0.03, -0.21, 0.17, -12, 4, 0, 20, 0.8, 0.30],
		"aim": [36, 8, 0.0], "stand": [16, 0, 0.0], "quick": [23, 9],
		"kick": [0.038, 6, 6, 3, 16, 0.70], "step": [0.029, 0.034, 8.5, 7, 0.03],
	},
	# a slug gun: up across the chest, the weight on the left arm, rammed forward to fire
	"brecha": {
		"butt": Vector3(0, 0.0, 0.253),
		"up": [-2, 0, 0, 40, 0], "ready": [-0.10, -0.27, 0.22, 34, 40, -12, 10, 0.8, 0],
		"run": [-0.12, -0.22, 0.24, 30, 50, -10, 6, 0.9, 0], "sprint": [-0.13, -0.24, 0.24, 46, 46, -8, 0, 1.0, 0],
		"work": [0.0, -0.20, 0.20, 0, 0, 0, 26, 0.8, 0],
		"aim": [40, 10, 0.0], "stand": [22, 4, 0.02], "quick": [15, 6.5],
		"kick": [0.080, 11, 15, 9, 10, 0.58], "step": [0.044, 0.040, 10, 10, 0.05],
	},
	# a crossbow, a hunter's: kept low and pointing ahead of the feet, for its limbs are as wide as the one who carries it; no kick, it is dragged ahead
	"virote": {
		"butt": Vector3(0, 0.0, 0.27),
		"up": [-2, 0, 0, 32, 0], "ready": [-0.05, -0.25, 0.22, -40, 24, 12, 14, 0.9, 0],
		"run": [-0.06, -0.21, 0.25, -34, 28, 14, 8, 0.95, 0], "sprint": [-0.09, -0.20, 0.22, -40, 24, 16, 4, 1.0, 0],
		"work": [-8, 6, 0, 30, 0],
		"aim": [34, 8, 0.0], "stand": [16, 4, 0.03], "quick": [17, 7],
		"kick": [-0.024, -2.6, -2, -1.5, 22, 0.45], "step": [0.021, 0.021, 5, 5, 0.04],
		"folds": {"limb_l": 45.0, "limb_r": -45.0},
	},
	# both hands close to the chest, arms out to fire
	"shrike": {
		"up": [-0.17, -0.05, 0.36, 0, 0, 0, 8, 0, 0], "ready": [-0.16, -0.21, 0.24, -24, 6, 4, 6, 0.4, 0],
		"run": [-0.15, -0.20, 0.23, -30, 26, 10, 4, 0.8, 0], "one": "swing",
		"work": [-0.15, -0.15, 0.31, 0, 0, 0, 6, 0.6, 0],
		"aim": [8, 3, 0.09], "stand": [5, 1, 0.0], "quick": [24, 9],
		"kick": [0.06, 30, 4, 4, 13, 0.72], "step": [0.029, 0.034, 10, 8.5, 0.03],
	},
	# a show-off's twin barrel: muzzles up beside the shoulder, one side to the enemy; flat out it is held up by the ear in the right hand alone
	"estalo": {
		"up": [-0.12, -0.05, 0.34, 0, 0, 7, 24, 0, 0], "ready": [-0.13, -0.17, 0.23, 48, 8, 6, 16, 0.8, 0],
		"run": [-0.12, -0.15, 0.24, 40, 22, 8, 8, 0.9, 0], "sprint": [0.05, 0.0, 0.16, 66, 6, -10, -8, 1.0, 0], "one": "carry",
		"work": [-0.14, -0.17, 0.29, 4, 0, 0, 12, 0.7, 0],
		"aim": [22, 5, 0.07], "stand": [20, -2, 0.0], "quick": [30, 11],
		"kick": [0.055, 34, 9, 6, 13.5, 0.62], "step": [0.037, 0.041, 13.5, 12, 0.02],
	},
	# an instrument: square to the target, arms long, dead level; on the run across the chest in both hands
	"fagulha": {
		"up": [-0.17, -0.05, 0.40, 0, 0, 0, 2, 0, 0], "ready": [-0.16, -0.18, 0.25, -6, 42, 14, 6, 0.6, 0],
		"run": [-0.16, -0.16, 0.24, 6, 46, 18, 4, 0.9, 0], "sprint": [-0.15, -0.18, 0.23, 18, 52, 22, 0, 1.0, 0],
		"work": [-0.15, -0.15, 0.31, 0, 0, 0, 4, 0.6, 0],
		"aim": [2, 1, 0.11], "stand": [2, 4, 0.02], "quick": [20, 8],
		"kick": [0.022, 11, 2, 1.5, 19, 0.85], "rail": [0.085, 36, 7, 8, 10, 0.60], "step": [0.018, 0.021, 5, 5, 0.03],
	},
	# a fighter's guard: the blade cocked at the ribs, the empty hand out in front
	"knife": {
		"up": [-0.02, -0.18, 0.24, 0, 0, 0, 20, 0.5, 0], "ready": [-0.02, -0.18, 0.24, 0, 0, 0, 20, 0.5, 0], "run": [-0.02, -0.10, 0.27, 0, 0, 0, 14, 0.6, 0], "one": "swing",
		"aim": [20, 0, 0.0], "stand": [20, 5, 0.03], "quick": [24, 10],
		"kick": [0.0, 0, 0, 0, 20, 0.8], "step": [0.024, 0.034, 7, 7, 0.02],
	},
}
## The rifle in the left hand alone, low across the belly, while the right one has other work.
const ASIDE := [-0.11, -0.36, 0.17, 10, 48, 20, -4, 0.8, 0.30]
## One hand on it, the other on a wall.
const WALL := [-0.03, -0.15, 0.30, 14, -6, 0, 0, 0.4, 0]
## Where the butt rests, from the shoulder joint, as the chest is turned (right, up, back): pressed into the vest.
const POCKET := Vector3(-0.03, -0.04, -0.125)
## How far each body's chest stands out further than Veto's, whose arms and shoulders all of this is worked out on, metres.
const THICK := {"radar": 0.03, "diesel": 0.115, "vertigo": 0.025, "nitro": 0.03, "eclipse": 0.04, "tundra": -0.01, "auditor": 0.065}

const HOLDS := ["up", "ready", "run", "sprint", "work", "aside", "wall"]

static var _made: Dictionary = {}

## The table of a weapon with its holds worked out: angles in radians, every hold with all its numbers.
static func of(id: String) -> Dictionary:
	if _made.has(id):
		return _made[id]
	var spec: Dictionary = WeaponDB.get_spec(id)
	var kind: StringName = &"knife" if spec["slot"] == "melee" else (&"pistol" if spec.get("category", "") == "sidearm" else &"rifle")
	var like: String = id if WEAPONS.has(id) else {&"knife": "knife", &"pistol": "shrike", &"rifle": "peregrine"}[kind]
	var out: Dictionary = (WEAPONS[like] as Dictionary).duplicate()
	out["kind"] = kind
	out["aside"] = ASIDE
	out["wall"] = WALL
	for hold: String in HOLDS:
		out[hold] = _full(out.get(hold, out["up"]), out.get("butt", Vector3.ZERO), hold == "sprint" and out.get("one", "") == "carry")
	_made[id] = out
	return out

static func _full(hold: Array, butt: Vector3, one: bool) -> PackedFloat32Array:
	var h := hold.duplicate()
	if h.size() == 5:
		h = [0, 0, 0, h[0], h[1], h[2], h[3], 0, h[4]]
	h.append(1 if hold.size() == 5 else 0)
	h.append(1 if one else 0)
	for i: int in [RAISE, LEFT, TIP, BLADE]:
		h[i] = deg_to_rad(h[i])
	if hold.size() == 5:
		# the palm lies 33 mm under the tang the models are measured from
		var at := POCKET - Basis(Vector3.UP, h[BLADE]) * Basis.from_euler(Vector3(h[RAISE], h[LEFT], h[TIP]), EULER_ORDER_YXZ) * (butt + Vector3(0, 0.033, 0))
		h[SIDE] = at.x
		h[HIGH] = at.y
		h[AHEAD] = -at.z
	return PackedFloat32Array(h)
