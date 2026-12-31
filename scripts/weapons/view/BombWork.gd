class_name BombWork
extends Node3D

# What the hands work with at the bomb, in the eye's space: the bomb itself, while it is planted; and turned round, with its
# lid off, while it is taken apart: four wires over a terminal block, and the knife its owner carries. The moves are "plant"
# and "defuse" in sets/Body.gd.
#
# A wire runs from a post on the near rail to one on the far rail. The left hand pinches it and draws it up into a tent; the
# knife crosses the far strand, and the wire bends round its edge wherever that is; then it parts there. One end springs back
# to its post, the other stays in the fingers and is pulled out of the bomb.

const BODY := preload("res://scripts/weapons/view/sets/Body.gd")
const WIRES: Array[Color] = [Color(0.55, 0.04, 0.03), Color(0.50, 0.40, 0.05), Color(0.05, 0.13, 0.45), Color(0.62, 0.60, 0.55)]
const ORDER: Array[int] = [1, 2, 0, 3]                 # nobody cuts them from left to right
const THICK := 0.0021
const BLOCK := Vector3(0.0, 0.2080, 0.1575)            # the middle of the block on the deck of the case (its own space, metres)
const POST := Vector2(0.036, 0.013)                    # a post is this far from there, and this high
const PITCH := 0.034                                   # from one wire to the next
const CREST := 0.027                                   # how high a slack wire stands
const SEGS := 9                                        # rods in one wire
const LED_PLANT := Vector3(0.063, 0.2665, -0.074)
const LED_BLOCK := Vector3(-0.083, 0.2160, 0.1575)
const RED := Color(1.0, 0.05, 0.02)
const GREEN := Color(0.12, 1.0, 0.25)
# the cutting edge, in the knife's space: along it (z) from the point to the heel, and how low it is there (y)
const EDGE := {"knife": [Vector3(0, -0.0614, -0.12), Vector3(0, -0.0486, -0.11), Vector3(0, -0.0384, -0.10), Vector3(0, -0.0309, -0.09), Vector3(0, -0.0258, -0.08), Vector3(0, -0.0223, -0.07)],
	"butterfly": [Vector3(0, -0.0112, -0.158), Vector3(0, -0.0105, -0.13), Vector3(0, -0.0097, -0.11), Vector3(0, -0.0103, -0.092)]}
# The Karambit is turned over in the fist by its ring, as in its own inspect (phi, idx, open: KnifeMoves), only quicker
const FLIP := {"phi": [[0.0, 0.0], [0.17, 0.0], [0.31, 118.0], [0.38, 100.0, 1], [0.62, -180.0]],
	"idx": [[0.0, 0.0], [0.11, 0.0], [0.23, 1.0], [0.60, 1.0], [0.74, 0.0]],
	"open": [[0.0, 0.0], [0.08, 0.0], [0.15, 1.0], [0.26, 1.0], [0.36, 0.0]]}
const FLIP_END := 0.74
const FLIP_RATE := 1.75
const FETCH := 0.15                                    # what the hand held is out of sight by now, and the knife is in it

var moved := Transform3D.IDENTITY                    # how far the hands' work is from where their poses are written for
var strands: Array[Transform3D] = []                 # every rod of the wires as drawn (for tests: headless, a MultiMesh forgets)
var led := 0.0                                       # how brightly the lamp burns
var cuts := 0                                        # wires cut so far
var _case: Node3D
var _knife: Node3D
var _knife_id := "knife"
var _wire: MeshInstance3D                            # the length of it that comes out of the fingers
var _paint: StandardMaterial3D
var _rods: MultiMesh
var _lamp: StandardMaterial3D
var _glow: OmniLight3D
var _rest: Transform3D
var _age := 0.0                                      # how far into the first round of it
var _time := -1.0
var _moves: KnifeMoves
var _in_hand := false                                # the knife was in the hand already
var _hold := {"phi": 0.0, "idx": 0.0, "open": 0.0, "ripple": 0.0}
var _flip := 0.0
var _parted := -1.0                                  # seconds since the wire was cut, -1: it is whole
var _at := Vector3.ZERO                              # where
var _flash := 0.0                                    # what is left of the spark's light

func _init(rig: ViewmodelRig, defusing: bool, knife_id: String = "knife") -> void:
	var b: Dictionary = BODY.BOMB
	_case = Node3D.new()
	var model := (load(b["scene"]) as PackedScene).instantiate() as Node3D
	model.scale = Vector3.ONE * float(b["scale"])
	_case.add_child(model)
	add_child(_case)
	_rest = Transform3D(ViewmodelRig._euler(b["rot"]), b["at"])
	if defusing:
		var turned := ViewmodelRig._euler(b["open_rot"])
		_rest = Transform3D(turned, (b["block"] as Vector3) - turned * BLOCK)
		_open_up()
		_take_knife(rig, "butterfly" if knife_id == "butterfly" else "knife")
	var bead := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.0042
	m.height = 0.0070
	m.radial_segments = 12
	m.rings = 6
	bead.mesh = m
	_lamp = StandardMaterial3D.new()
	_lamp.albedo_color = Color(0.10, 0.01, 0.01)
	_lamp.emission_enabled = true
	_lamp.emission = RED
	_lamp.roughness = 0.25
	bead.material_override = _lamp
	bead.position = LED_BLOCK if defusing else LED_PLANT
	_case.add_child(bead)
	_glow = OmniLight3D.new()
	_glow.omni_range = 0.22
	_glow.light_color = RED
	_glow.light_energy = 0.0
	_glow.light_cull_mask = ViewmodelRig.LAYER
	_glow.shadow_enabled = false
	add_child(_glow)

# ---- the open bomb ----

static func _skin(rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	return m

static func _many(mesh: PrimitiveMesh, count: int, rough: float) -> MultiMeshInstance3D:
	mesh.material = _skin(rough)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	return mi

static func _rod(radius: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = 1.0
	m.radial_segments = 8
	m.rings = 1
	return m

# the block: a tray, two rails of screws with a rib between every two wires, and the wires
func _open_up() -> void:
	var parts: Array = [[Vector3(0, 0.002, 0), Vector3(0.186, 0.006, 0.100), Color(0.016, 0.018, 0.020)]]
	for side: float in [-1.0, 1.0]:
		parts.append([Vector3(0, 0.0065, side * POST.x), Vector3(0.150, 0.010, 0.017), Color(0.055, 0.060, 0.064)])
		parts.append([Vector3(side * 0.0915, 0.006, 0), Vector3(0.004, 0.013, 0.100), Color(0.085, 0.090, 0.092)])
		for i in 5:
			parts.append([Vector3((i - 2.0) * PITCH, 0.0105, side * POST.x), Vector3(0.0032, 0.010, 0.019), Color(0.030, 0.033, 0.036)])
	var blocks := _many(BoxMesh.new(), parts.size(), 0.62)
	for i in parts.size():
		blocks.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(parts[i][1]), BLOCK + (parts[i][0] as Vector3)))
		blocks.multimesh.set_instance_color(i, parts[i][2])
	_case.add_child(blocks)
	var screws := _many(_rod(1.0), 8, 0.35)
	for i in 8:
		screws.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(0.0062, 0.005, 0.0062)), _post(i % 4, 1.0 if i > 3 else -1.0) - Vector3(0, 0.0015, 0)))
		screws.multimesh.set_instance_color(i, Color(0.42, 0.30, 0.12))
	_case.add_child(screws)
	var rods := _many(_rod(THICK), 4 * SEGS, 0.45)
	_rods = rods.multimesh
	add_child(rods)
	strands.resize(4 * SEGS)
	_wire = MeshInstance3D.new()
	_wire.mesh = _rod(THICK)
	_paint = StandardMaterial3D.new()
	_paint.roughness = 0.45
	_paint.albedo_color = WIRES[ORDER[0]]
	_wire.material_override = _paint
	add_child(_wire)

# the wires' and the block's shaders, on a speck that is drawn once (ViewmodelRig.warm_up)
static func warm_up(speck: Node3D) -> void:
	for mesh: PrimitiveMesh in [BoxMesh.new(), _rod(1.0)]:
		var one := _many(mesh, 1, 0.5)
		one.multimesh.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.05), Vector3.ZERO))
		one.multimesh.set_instance_color(0, Color.BLACK)
		one.layers = ViewmodelRig.LAYER
		speck.add_child(one)

# where a wire is screwed down, in the case's space (it is seen from behind: the first wire is on the eye's left)
static func _post(wire: int, side: float) -> Vector3:
	return BLOCK + Vector3((1.5 - wire) * PITCH, POST.y, side * POST.x)

static func _aside(wire: int) -> float:
	return (wire - 1.5) * PITCH

# ---- the knife ----

# The one its owner carries, whatever weapon is put away for it. The poses are laid so that its own edge meets the wire: with
# the heel of the edge at the end of a stroke, with the point at its start.
func _take_knife(rig: ViewmodelRig, id: String) -> void:
	_knife_id = id
	_knife = (load(WeaponDB.get_model_path(id, rig.finish)) as PackedScene).instantiate()
	SkinCatalog.apply_skin(_knife, rig.finish if rig.finish != "" else WeaponDB.local_finish(id))
	add_child(_knife)
	_moves = rig._butterfly if id == "butterfly" else rig._karambit
	_moves._build(rig)
	_in_hand = rig._kind == "knife" and rig._knife == _moves and not _moves._seen.is_empty()
	if _in_hand:
		if id == "butterfly":
			var b := _moves as ButterflyMoves
			b._blend_from_here(0.10)
			b._regrip = 0.0 if b._loose > 0.01 else 1.0
		else:
			for k: String in _hold:
				_hold[k] = float(_moves._seen[k])
	var seat := _seat_closed(rig)
	var pull: Vector3 = BODY.POSES["l_wire"]["at"]
	var far := _rest * _post(0, 1.0)
	far.x = 0.0
	var to := pull.lerp(far, 0.50)
	var last := Vector3.ZERO
	for row: Array in [["cut", EDGE[id].size() - 2, 0.013], ["saw", 1, 0.006], ["off", 0, 0.0]]:
		var f: Array = _moves._fist(rig, row[0])
		var hand := Transform3D(Basis(f[1] as Quaternion), f[0])
		var k := hand * seat
		var down := (k.basis * Vector3.DOWN).normalized()
		var by := to + down * float(row[2]) - k * (EDGE[id][row[1]] as Vector3)
		if row[0] == "off":                                  # drawn back to the right, and off the wire the way it will come on to it
			by = last + Vector3(0.095, -0.020, 0.0) - down * 0.040 - hand.origin
		hand.origin += by
		last = hand.origin
		rig._poses["r_knife_" + row[0]] = {"xf": hand, "curl": _curl_closed(rig), "cam": true, "held": true, "elbow": (f[2] as Vector3) + by * 0.5}

func _seat_closed(rig: ViewmodelRig) -> Transform3D:
	return Transform3D(Basis.IDENTITY, ButterflyMoves.SEATS["fist"][0]) if _knife_id == "butterfly" else _moves.knife_in_hand(rig._right, 0.0, 180.0)

func _curl_closed(rig: ViewmodelRig) -> PackedFloat32Array:
	return HandRig.curl_deg(ButterflyMoves.CURLS["fist"]) if _knife_id == "butterfly" else _moves.grasp_fwd(rig)

# How it lies in the hand this frame, and the fingers with it: [Transform3D, curl]. Out of a fist that has it already it is
# turned over; out of the pocket it is opened on the way up. Either is the knife's own move, so no finger is in its way.
func _grasp(rig: ViewmodelRig, delta: float) -> Array:
	if _knife_id == "butterfly":
		var b := _moves as ButterflyMoves
		if b._curls.is_empty():
			for k: String in ButterflyMoves.CURLS:
				b._curls[k] = HandRig.curl_deg(ButterflyMoves.CURLS[k])
		var was := [b.move, b._clip, b._t]
		var opening := not _in_hand
		b.move = "draw" if opening else "idle_a"
		b._clip = ButterflyMoves.MOVES[b.move]
		if _in_hand and b._regrip < 1.0:                      # (caught first, if it was turning)
			b._regrip = minf(1.0, b._regrip + delta / 0.16)
		else:
			_flip += delta * (0.95 if opening else 1.7)
		b._t = _flip
		var h := b._hold_now(rig)
		if _in_hand and b._regrip < 1.0:
			h = b._recatch(rig, h)
		b.move = was[0]
		b._clip = was[1]
		b._t = was[2]
		var blade := _knife.find_child("blade", true, false) as Node3D
		var bite := _knife.find_child("handle_bite", true, false) as Node3D
		blade.rotation.x = deg_to_rad(h[5])
		bite.position = ButterflyMoves.SAFE + blade.basis * (ButterflyMoves.BITE - ButterflyMoves.SAFE)
		bite.rotation.x = deg_to_rad(h[6])
		var turn := Basis(h[1] as Quaternion) * Basis(Vector3.RIGHT, deg_to_rad(h[4]))
		return [Transform3D(turn, (h[0] as Vector3) - turn * (h[2] as Vector3)), h[3]]
	var home := _flip > 0.0 or not _in_hand
	if not home and (float(_hold["idx"]) > 0.0 or absf(wrapf(float(_hold["phi"]), -180.0, 180.0)) > 0.01 or not _moves._loft.is_equal_approx(Transform3D.IDENTITY)):
		_moves._catch(rig, _hold, delta)
	else:
		_moves._loft = Transform3D.IDENTITY
		_flip = minf(FLIP_END, _flip + delta * FLIP_RATE)
		for k: String in FLIP:
			_hold[k] = ViewClip.ev(FLIP[k], _flip)
		_hold["open"] = maxf(_hold["open"], KnifeMoves.REST_LOOSE * (1.0 - smoothstep(0.0, 0.08, _flip)))
	var busy := _moves._busy
	_moves._busy = 1.0
	var c := _moves._curl(_hold)
	_moves._busy = busy
	return [_moves._loft * _moves.knife_in_hand(rig._right, _hold["idx"], _hold["phi"]), c]

# ---- every frame, before the hands are placed: where the bomb is, and with it the work ----

func pose(clip: Dictionary, t: float) -> void:
	var m := ViewClip.at(clip.get("case", {}), t)
	if _knife != null:
		_age = maxf(_age, t)
		if t < float(clip["wire"][0]):                          # the next one
			_parted = -1.0
		var up := smoothstep(0.0, 0.30, _age)                  # (it is drawn close, once)
		_case.transform = Transform3D(ViewmodelRig._euler((m[1] as Vector3) + Vector3(-14.0 * (1.0 - up), 0, 0)) * _rest.basis, _rest.origin + (m[0] as Vector3) + Vector3(0, -0.24 * (1.0 - up), 0))
		var next: Array = clip["next"]
		var over := smoothstep(float(next[0]), float(next[1]), t)
		moved = Transform3D(Basis.IDENTITY, Vector3(lerpf(_aside(_row(0)), _aside(_row(1)), over), 0, 0))
		return
	# every key gives under the finger, and the case with it
	var press := _press(t)
	_case.transform = Transform3D(ViewmodelRig._euler((m[1] as Vector3) + Vector3(-1.1 * press, 0, 0)) * _rest.basis, _rest.origin + (m[0] as Vector3) + Vector3(0, -0.0034 * press, -0.0012 * press))
	moved = _case.transform * _rest.affine_inverse()

# the wire that is worked on, or the one after it. (`cuts` is counted up when the wire parts, before the hands move on)
func _row(ahead: int) -> int:
	return ORDER[(_done() + ahead) % ORDER.size()]

# wires that are cut and done with
func _done() -> int:
	return (cuts - (1 if _parted >= 0.0 else 0)) % ORDER.size()

static func _typing(t: float) -> bool:
	return t > 0.60 and t < 2.44

# 0..1, how far the key under the finger is down: struck at once, let up slower
static func _press(t: float) -> float:
	if not _typing(t):
		return 0.0
	var beat := t / BODY.KEY_SEC
	var off := beat - roundf(beat)
	return exp(-pow(off * (9.0 if off < 0.0 else 5.0), 2.0))

# the typing finger: how far it is from the middle of the pad, in the eye's space. It lifts, travels, waits over the key, strikes
func finger(t: float) -> Vector3:
	if _knife != null or not _typing(t):
		return Vector3.ZERO
	var beat := t / BODY.KEY_SEC
	var i := int(beat)
	var u := beat - i
	var key: Vector2 = BODY.KEYS[i % BODY.KEYS.size()].lerp(BODY.KEYS[(i + 1) % BODY.KEYS.size()], smoothstep(0.16, 0.66, u))
	var up := 0.022 * smoothstep(0.05, 0.42, u) * (1.0 - smoothstep(0.76, 0.98, u))
	return _rest.basis * Vector3(key.x, up, key.y)

# ---- and after them: the lamp, the knife in the right hand, the wire in the left one ----

func follow(rig: ViewmodelRig, clip: Dictionary, t: float) -> void:
	var delta := clampf(rig._time - _time, 0.0, 0.05) if _time >= 0.0 else 0.0
	_time = rig._time
	if _knife == null:
		_shine(_arming(t), RED, delta)
		return
	var eye := rig._pivot.transform
	_hold_knife(rig, eye, delta)
	var c: PackedFloat32Array = rig._seen["L"][1]
	_string(rig, clip, t, delta, eye * (rig._left.transform * (rig._left.finger_points("index", c[3], c[4], c[5])[0][3] as Vector3)))
	# the armed lamp beats; when a wire goes it stutters, and after the last one it is another colour
	var beat := exp(-6.0 * fposmod(_time * 1.6, 1.0))
	if _parted >= 0.0 and _parted < 0.34:
		beat = 1.0 if sin(_parted * 118.0) + sin(_parted * 71.0) > 0.1 else 0.0
	_shine(beat, GREEN if cuts >= 4 else RED, delta)

# while it is planted: a blink for every key, and when the code is in, three quick ones and it stays lit
static func _arming(t: float) -> float:
	if t < 2.44:
		return 0.06 + 0.94 * _press(t)
	return 1.0 if t > 2.80 or fposmod(t - 2.46, 0.12) < 0.065 else 0.0

func _shine(how: float, tint: Color, delta: float) -> void:
	led = how
	_lamp.emission = tint
	_lamp.emission_energy_multiplier = 0.15 + 3.2 * how
	_flash = move_toward(_flash, 0.0, delta / 0.09)
	_glow.light_color = tint.lerp(Color(0.70, 0.84, 1.0), minf(1.0, _flash * 3.0))
	_glow.light_energy = 0.30 * how + 2.4 * _flash * _flash
	_glow.position = _at if _flash > 0.0 else _case.transform * ((LED_PLANT if _knife == null else LED_BLOCK) + Vector3(0, 0.020, 0))

func _hold_knife(rig: ViewmodelRig, eye: Transform3D, delta: float) -> void:
	var right: Array = rig._seen["R"]
	var xf: Transform3D = right[0]
	if rig._kind == "knife":
		rig._model.visible = false
	if not _in_hand:                                                      # down out of the picture with the weapon, and up again with the knife
		xf.origin += eye.basis.inverse() * Vector3(0.02, -0.36, 0.06) * smoothstep(0.0, FETCH, _age) * (1.0 - smoothstep(FETCH + 0.02, 0.46, _age))
	_knife.visible = _in_hand or _age > FETCH
	if _knife.visible:
		var g := _grasp(rig, delta)
		right[1] = g[1]
		rig._right.apply(xf, g[1], eye.affine_inverse() * (right[2] as Vector3))
		_knife.transform = eye * xf * (g[0] as Transform3D)
	elif not _in_hand:
		rig._right.apply(xf, right[1], eye.affine_inverse() * (right[2] as Vector3))
	right[0] = xf

# where the edge bends the wire that runs from one point to another, or nowhere (then: ZERO)
func _bite(from: Vector3, to: Vector3) -> Vector3:
	var out := Vector3.ZERO
	var least := 0.05
	var down := (_knife.transform.basis * Vector3.DOWN).normalized()
	var edge: Array = EDGE[_knife_id]
	for i in edge.size() - 1:
		var near := Geometry3D.get_closest_points_between_segments(_knife.transform * (edge[i] as Vector3), _knife.transform * (edge[i + 1] as Vector3), from, to)
		var off := near[0] - near[1]
		if off.length() < least:
			least = off.length()
			out = near[0] if off.dot(down) > 0.6 * off.length() and least < 0.022 else Vector3.ZERO
	return out

func _string(rig: ViewmodelRig, clip: Dictionary, t: float, delta: float, tip: Vector3) -> void:
	var span: Array = clip["wire"]
	if _parted >= 0.0:
		_parted += delta
	elif t >= float(span[1]):
		_parted = 0.0
	var now := _row(0)
	var flat := _case.transform.basis
	for w in 4:
		var near := _case.transform * _post(w, -1.0)
		var far := _case.transform * _post(w, 1.0)
		var lean := 1.0 if w % 2 == 0 else -1.0
		if w != now:
			if ORDER.find(w) < _done():
				_lay(w, _stub(far, flat, lean, 9.0, Vector3.ZERO), 0)
			else:
				_lay(w, _arc(near, far, flat.y * (CREST - POST.y), SEGS), 0)
			continue
		if _paint.albedo_color != WIRES[w]:
			_paint.albedo_color = WIRES[w]
		_wire.visible = true
		if _parted < 0.0:
			var from := (near + far) * 0.5 + flat.y * (CREST - POST.y)
			from = from.lerp(tip, smoothstep(float(span[0]) - 0.07, float(span[0]) + 0.03, t))
			var slack := (1.0 - smoothstep(float(span[0]), float(span[0]) + 0.20, t)) * 0.010
			var at := _bite(from, far)
			_run(_wire, from, at if at != Vector3.ZERO else from.lerp(far, 0.25) + flat.y * slack * 0.5)
			var rest := _arc(_wire.transform * Vector3(0, -0.5, 0), far, flat.y * slack * 0.5, 4)
			_lay(w, _arc(near, from, flat.y * slack, 5), 0)
			_lay(w, rest, 5)
			_at = at if at != Vector3.ZERO else from.lerp(far, 0.45)
			continue
		if _parted == 0.0:                                     # snap
			cuts += 1
			_flash = 1.0
			if rig._pivot.visible:
				rig._fx.spark(rig._pivot.transform.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, 0.5), _at), 22, 0.75, Color(0.72, 0.86, 1.0))
		var gone := t > float(clip["next"][0]) + 0.02          # (what is pulled out is dropped out of sight)
		_wire.visible = not gone
		var ring := exp(-9.0 * _parted) * sin(_parted * 58.0)
		var away := 1.0 - exp(-26.0 * _parted)
		_run(_wire, tip, tip + (_at - tip).lerp(Vector3(0.016, -0.034, -0.006), away) + Vector3(0.010, 0.006, 0.0) * ring)
		var end := tip + (near - tip).lerp(Vector3(-0.012, -0.062, 0.004), 1.0 - exp(-18.0 * maxf(0.0, _parted - 0.07))) + Vector3(-0.012, 0.0, 0.008) * ring
		_lay(w, _arc(end, tip, Vector3(0.010, 0.0, 0.0) * away, 5 if not gone else 0), 0)
		_lay(w, _stub(far, flat, lean, _parted, _at), 5)

# what is left on the far post: it springs back from where it was cut, trembles and stays curled
func _stub(post: Vector3, flat: Basis, lean: float, since: float, cut: Vector3) -> PackedVector3Array:
	var end := post + flat * Vector3(0.011 * lean, 0.017, 0.013)
	if since < 1.0:
		end = cut.lerp(end, 1.0 - exp(-24.0 * since)) + flat * Vector3(0.011, 0.007, 0.0) * exp(-8.0 * since) * sin(since * 62.0)
	return _arc(post, end, flat.y * 0.011, 4)

# a bent wire in so many rods, its middle that far off the straight line
static func _arc(from: Vector3, to: Vector3, off: Vector3, count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in count + 1:
		var u := float(i) / maxi(count, 1)
		out.append(from.lerp(to, u) + off * (4.0 * u * (1.0 - u)))
	return out

static func _between(from: Vector3, to: Vector3) -> Transform3D:
	var d := to - from
	var l := maxf(d.length(), 0.0001)
	var y := -d / l
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x, y * l, x.cross(y)), from + d * 0.5)

static func _run(rod: Node3D, from: Vector3, to: Vector3) -> void:
	rod.transform = _between(from, to)

func _lay(wire: int, way: PackedVector3Array, first: int) -> void:
	for i in range(first, SEGS):
		var k := i - first
		var on := k < way.size() - 1
		var at := wire * SEGS + i
		strands[at] = _between(way[k], way[k + 1]) if on else Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		_rods.set_instance_transform(at, strands[at])
		_rods.set_instance_color(at, WIRES[wire])

# The work is broken off or done: the bomb goes down out of the picture as the hands leave it
func leave(rig: ViewmodelRig) -> void:
	if _knife != null and rig._pivot.visible:
		rig._fx.drop_part(_case, Vector3(0.0, -1.1, 0.1), Vector3(-1.2, 0.0, 0.3))
