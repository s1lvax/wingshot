class_name ThrowableVisual
extends Node3D
## A thrown flash, smoke or molly as it is seen. The match alone knows where it is: this node is put there. How it turns, rolls
## and comes to lie, how finely it is drawn and what casts its shadow are made up here, from nothing but how that place moves.

const DIR := "res://assets/models/weapons/%s.glb"
const T := preload("res://scripts/fx/UtilityTunables.gd")

static var _whole: Dictionary[String, Mesh] = {}        # file -> its mesh
static var _cut: Dictionary = {}                        # file -> that mesh in pieces
static var _fuel: ShaderMaterial

var kind := "smoke"
var velocity := Vector3.ZERO                            # as seen: how the place moves, metres a second
var _display := Node3D.new()
var _near: MeshInstance3D
var _far: MeshInstance3D
var _shadow: MeshInstance3D
var _turn := Basis.IDENTITY
var _spin := Vector3.ZERO                               # about the world's axes, radians a second
var _moved := Vector3.ZERO                              # so far, in so many seconds, since `velocity` was last measured
var _took := 0.0
var _placed := false
var _hit := false
var _lying := 0.0                                       # 0 tumbling, 1 along the floor
var _down_for := 0.0                                    # seconds it has lain there
var _was := Basis.IDENTITY                              # how it came down
var _axis := Vector3.RIGHT                              # its top, once it lies
var _roll := 0.0                                        # about that, 0: the label up

func _init(what: String = "smoke") -> void:
	kind = what if T.RADIUS.has(what) else "smoke"
	add_child(_display)
	_near = _show(_flying(kind + "_lod1"))
	_far = _show(_flying(kind + "_lod2"))
	_shadow = _show(whole(kind + "_shadow"))
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_detail(0.0)

# In the air a canister has lost its pin and its spoon; the bottle is whole
func _flying(file: String) -> Mesh:
	return whole(file) if kind == "molly" else pieces(kind, file)["body"]

func _show(mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_display.add_child(mi)
	return mi

# ---- how finely it is drawn ----

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		_detail(global_position.distance_to(camera.global_position))

func _detail(distance: float) -> void:
	var quality := GameConfig.graphics_quality
	var close := distance < T.LOD2_AT and quality != "low"
	_near.visible = close
	_far.visible = not close and distance < T.HIDE_AT
	_far.transparency = clampf(inverse_lerp(T.FADE_AT, T.HIDE_AT, distance), 0.0, 1.0)
	_shadow.visible = distance <= T.SHADOW_AT and quality in ["high", "ultra"]

# ---- how it moves ----

## `at`: where the match has it now, `floor_y`: the floor under that (-INF: none), `vel`: how fast it goes, if the match says
## (a guest is only told places). `id` makes one throw unlike the next, and the same on every screen.
func follow(at: Vector3, floor_y: float, delta: float, id: int = 0, vel: Vector3 = Vector3.ZERO) -> void:
	_moved += at - global_position if _placed else Vector3.ZERO
	_took += delta
	_placed = true
	global_position = at
	var thrown := _spin == Vector3.ZERO and _lying == 0.0
	var known := vel != Vector3.ZERO or _took > 0.066 or thrown and _moved != Vector3.ZERO     # (it moves on the match's ticks, not on every frame)
	if known:
		velocity = vel if vel != Vector3.ZERO else _moved / maxf(_took, 0.001)
		_moved = Vector3.ZERO
		_took = 0.0
	var high := at.y - floor_y                          # of the ball's middle: BALL_RADIUS when it lies there
	if high < MapData.BALL_RADIUS + 0.012 and absf(velocity.y) < 0.6:
		_lie(Vector3(velocity.x, 0.0, velocity.z), delta)
	else:
		_lying = 0.0                                    # (over an edge it goes on as it was rolling)
		if thrown and velocity != Vector3.ZERO:
			_tumble_with(T.SPIN[kind], 1.0, id)
		elif _hit and known:
			_tumble_with(1.0 / T.BOUNCE_ARM, T.BOUNCE_GRIP[kind], id + roundi(at.length() * 97.0))
		_hit = _hit and not known
		if _spin != Vector3.ZERO:
			_turn = (Basis(_spin.normalized(), _spin.length() * delta) * _turn).orthonormalized()
	_display.basis = _turn
	# The ball is wider than what is drawn: near the floor the model sinks until its own lowest point is what touches
	var low := lowest(kind, _turn)
	var sink := 1.0 - smoothstep(MapData.BALL_RADIUS, T.DROP_FROM, high)
	_display.position = Vector3(0.0, low - high if _lying > 0.0 else (low - MapData.BALL_RADIUS) * sink, 0.0)

## The match had it strike something: what comes next turns it another way
func bounced() -> void:
	_hit = true
	_moved = Vector3.ZERO
	_took = 0.0

## At once lying where it is, for a picture of it
func rest_at(at: Vector3, floor_y: float) -> void:
	follow(at, floor_y, 1.0)

## Where the bottle's rag burns
func rag() -> Vector3:
	return _display.global_transform * T.RAG_AT

# Top over foot the way it goes, a little askew. `much`: how much of the spin it had is gone
func _tumble_with(rate: float, much: float, chance: int) -> void:
	var across := Vector3.UP.cross(velocity)
	if across.length_squared() < 1e-6:
		across = Vector3.RIGHT
	var r := RandomNumberGenerator.new()
	r.seed = hash(chance)
	var askew := Vector3(r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0))
	var fresh: Vector3 = ((across.normalized() + askew * T.SPIN_LEAN[kind]) * rate + askew * T.BOUNCE_KICK[kind] * (1.0 if much < 1.0 else 0.0)) * velocity.length()
	_spin = _spin.lerp(fresh.limit_length(T.SPIN_MOST[kind]), much)

# On the floor: along it, across the way it goes, rolling as fast as it is moved
func _lie(level: Vector3, delta: float) -> void:
	var radius: float = T.RADIUS[kind]
	if _lying == 0.0:
		_was = _turn
		_down_for = 0.0
		_axis = Vector3.UP.cross(level)
		if _axis.length() < 0.05:                        # (straight down: the way its top leans)
			_axis = Vector3(_turn.y.x, 0.0, _turn.y.z)
		if _axis.length() < 0.05:
			_axis = Vector3.FORWARD.rotated(Vector3.UP, T.REST_YAW)
		_axis = _axis.normalized() * (-1.0 if _axis.dot(_turn.y) < 0.0 else 1.0)
		var face := _turn.z.slide(_axis)
		_roll = Vector3.UP.signed_angle_to(face, _axis) if face.length() > 0.05 and _turn != Basis.IDENTITY else 0.0
	_lying = minf(1.0, _lying + delta / T.LIE_SEC)
	# What is left of the way is known, so the roll is stretched a little to end with a good side up
	var ahead := _axis.cross(Vector3.UP)
	var pace := level.dot(ahead) / radius
	var left := absf(pace) * level.length() / (2.0 * MapData.BALL_ROLL_DECEL)
	var side: float = TAU / float(T.REST_SIDES[kind])
	var off := wrapf(-_roll - left * signf(pace), -side * 0.5, side * 0.5)
	_roll += clampf(pace * (1.0 + clampf(off * signf(pace) / maxf(left, 0.3), -0.5, 0.5)), -T.ROLL_MOST, T.ROLL_MOST) * delta
	if level.length() < 0.02:
		_roll += off * (1.0 - exp(-delta * 14.0))       # it rocks on to that side
	var up := Vector3.UP.rotated(_axis, _roll)
	_spin = _axis * clampf(pace, -T.ROLL_MOST, T.ROLL_MOST)
	_turn = Basis(_was.get_rotation_quaternion().slerp(Basis(_axis.cross(up), _axis, up).get_rotation_quaternion(), smoothstep(0.0, 1.0, _lying)))
	_down_for += delta
	var rocks := maxf(0.0, 1.0 - _down_for / T.WOBBLE_SEC)       # from one rim to the other, less each time, then dead still
	if rocks > 0.0:
		_turn = Basis(ahead, deg_to_rad(T.WOBBLE[kind]) * rocks * rocks * sin(_down_for * TAU * T.WOBBLE_HZ[kind])) * _turn

## How far under its middle the lowest point of a model is that is turned like this
static func lowest(what: String, turn: Basis) -> float:
	var down := Vector3(-turn.x.y, -turn.y.y, -turn.z.y)     # (the world's down in the model's space)
	var out := 0.0
	for rim: Vector2 in T.RIMS[what]:
		var across := Vector2(down.x, down.z).length() * rim.y
		if what == "flash" and rim.x < 0.06:
			across = 0.0
			for k in 6:                                  # corners, with a flat towards the label
				across = maxf(across, (down.x * cos(k * TAU / 6.0) + down.z * sin(k * TAU / 6.0)) * rim.y / cos(PI / 6.0))
		out = maxf(out, down.y * rim.x + across)
	return out

# ---- the model's pieces ----

## A model is one mesh. What comes off it or moves in it is told apart by where its corners are:
## "pin" (with its ring), "spoon", "fuel"; all the rest is "body".
static func pieces(what: String, file: String) -> Dictionary:
	if _cut.has(file):
		return _cut[file]
	var from := whole(file) as ArrayMesh
	var out := {}
	for s in from.get_surface_count():
		var arrays := from.surface_get_arrays(s)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var lists := {}
		for i in range(0, index.size(), 3):
			var p := _piece(what, at[index[i]])
			if p != _piece(what, at[index[i + 1]]) or p != _piece(what, at[index[i + 2]]):
				p = "body"
			if not lists.has(p):
				lists[p] = []
			(lists[p] as Array).append_array([index[i], index[i + 1], index[i + 2]])
		for p: String in lists:
			if not out.has(p):
				out[p] = ArrayMesh.new()
			arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(lists[p])
			(out[p] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, from.surface_get_format(s) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)   # (as it was: another layout needs other shaders)
			(out[p] as ArrayMesh).surface_set_material((out[p] as ArrayMesh).get_surface_count() - 1, from.surface_get_material(s))
	_cut[file] = out
	return out

static func _piece(what: String, p: Vector3) -> String:
	var flat := absf(p.z)
	match what:
		"flash":
			if flat < 0.0021 and p.x < -0.0089 and p.y > 0.045: return "pin"
			if flat < 0.0053 and (p.x > 0.0250 and p.y > 0.003 or p.x > -0.0089 and p.y > 0.0675): return "spoon"
		"smoke":
			if flat < 0.0021 and p.x < -0.0109 and p.y > 0.0615: return "pin"
			if flat < 0.0063 and (p.x > 0.0312 and p.y > -0.001 or p.x > -0.0089 and p.y > 0.0808): return "spoon"
		"molly":
			if p.y < 0.0066 and p.y > -0.0795 and Vector2(p.x, p.z).length() < 0.0284: return "fuel"
	return "body"

static func whole(file: String) -> Mesh:
	if not _whole.has(file):
		var scene := (load(DIR % file) as PackedScene).instantiate()
		_whole[file] = mesh_in(scene).mesh
		scene.free()
	return _whole[file]

static func mesh_in(scene: Node) -> MeshInstance3D:
	return scene as MeshInstance3D if scene is MeshInstance3D else scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D

## All that a throwable is drawn with in the world, once and too small to see, solid and fading: its first throw finds the
## shaders built. (What the player's own hands show, they warm up themselves: ViewmodelRig.)
static func warm_up(parent: Node3D, at: Vector3) -> void:
	for what: String in T.RADIUS:
		var sample := ThrowableVisual.new(what)
		parent.add_child(sample)
		sample.global_position = at
		sample.scale = Vector3.ONE * 0.001
		sample.set_process(false)
		sample._near.visible = true
		sample._far.visible = true
		sample._far.transparency = 0.5
		sample._show(whole(what))                        # (in another player's hand)
		parent.get_tree().process_frame.connect(sample.queue_free, CONNECT_ONE_SHOT)

## The fuel of a held bottle, whose surface can be tipped (its shader's `tilt`)
static func fuel_material() -> ShaderMaterial:
	if _fuel == null:
		_fuel = ShaderMaterial.new()
		_fuel.shader = preload("res://shaders/fx_fuel.gdshader")
		_fuel.set_shader_parameter("skin", (whole("molly").surface_get_material(0) as BaseMaterial3D).albedo_texture)
	return _fuel
