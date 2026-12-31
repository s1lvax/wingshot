class_name Avatar
extends Node3D
## The body every player and bot wears. A controller makes one with Avatar.create() and feeds it an
## AvatarState each frame; see CONTRACT-chars.md.

const SKINS := ["veto", "radar", "diesel", "vertigo", "nitro", "eclipse", "tundra", "auditor"]
const SKIN_BULK := {"vertigo": 0.022, "tundra": 0.020, "eclipse": 0.018, "nitro": 0.018, "auditor": 0.014}
## Each kit's cloth: the roughness its texture has (from, to), what that is made into (from, to), and how bright the kit is. The
## textures came wet, 0.25 to 0.4 over whole suits, and the pale kits had the colour of the walls they stand in front of.
const CLOTH := {
	"veto": [Vector4(0.26, 0.90, 0.45, 0.92), 1.1], "radar": [Vector4(0.32, 0.66, 0.55, 0.90), 0.72],
	"diesel": [Vector4(0.34, 0.45, 0.55, 0.88), 1.1], "vertigo": [Vector4(0.27, 0.40, 0.50, 0.85), 1.1],
	"nitro": [Vector4(0.46, 0.72, 0.55, 0.88), 1.1], "eclipse": [Vector4(0.30, 0.39, 0.55, 0.88), 0.72],
	"tundra": [Vector4(0.58, 0.86, 0.62, 0.92), 0.72], "auditor": [Vector4(0.23, 0.31, 0.55, 0.88), 0.78],
}
const ZONES := ["head", "chest", "stomach", "arm", "leg"]
const HEAD_HEIGHT := 1.611
const TEAM_COLORS := {"attack": Color("#38b6c9"), "defense": Color("#e8873a"), "ffa": Color("#c9c2ae")}
const BODY_SHADER := preload("res://shaders/operator_body.gdshader")
const REVEAL_SHADER := preload("res://shaders/char_reveal.gdshader")
const THERMAL_SHADER := preload("res://shaders/operator_thermal.gdshader")
const JET_SHADER := preload("res://shaders/fx_jet.gdshader")
# how quick a person's steps are: [metres a second, whole cycles (two steps) a second]
const STEPS := [[0.0, 0.95], [1.4, 1.05], [3.0, 1.48], [4.9, 1.70], [6.85, 1.95], [10.0, 2.6]]
const SIDEWAYS := 0.40     # radians from straight to a side within which a body steps sideways; diagonals are runs with the hips turned
const SINKS := 0.65        # m/s the hips go down with when a body sets off or stops
const SHIFTS := 60.0       # m/s a second the blend of the steps moves: from one side over to the other
const EVEN := 0.06         # seconds: how slowly the legs take a new speed, so what jitters on the network does not reach them
const STUMBLE := 0.12      # seconds: a stop shorter than this was none, and the body goes on with the step it was in
const TURN_AT := 0.87      # standing: the aim may be this far from the feet before the body steps round after it
const FAR_SHADOW := 42.0   # metres: beyond this a body casts no shadow
const POSE_NEAR := 36.0    # metres as the eye has it (zoom counts): inside this a body is posed on every frame a 120 Hz screen has,
const POSE_MID := 60.0     # to here never less than 60 times a second, and beyond about 25 times

# hit shapes: [zone, bone a, bone b, radius, extend past b] in metres on the reference proportions
const HIT_LIMBS := [
	["arm", &"LeftUpperArm", &"LeftLowerArm", 0.062, 0.0], ["arm", &"LeftLowerArm", &"LeftHand", 0.052, 0.09],
	["arm", &"RightUpperArm", &"RightLowerArm", 0.062, 0.0], ["arm", &"RightLowerArm", &"RightHand", 0.052, 0.09],
	["leg", &"LeftUpperLeg", &"LeftLowerLeg", 0.092, 0.0], ["leg", &"LeftLowerLeg", &"LeftFoot", 0.07, 0.10],
	["leg", &"RightUpperLeg", &"RightLowerLeg", 0.092, 0.0], ["leg", &"RightLowerLeg", &"RightFoot", 0.07, 0.10],
]
const HIT_BONES := [&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck", &"Head", &"LeftShoulder", &"LeftUpperArm",
	&"LeftLowerArm", &"LeftHand", &"RightShoulder", &"RightUpperArm", &"RightLowerArm", &"RightHand",
	&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]

var combatant_id: String = ""
var skin: String = ""
var team: String = "attack"
var first_person: bool = false
var state: AvatarState = AvatarState.new()

var _pivot: Node3D
var _model: Node3D
var _skeleton: Skeleton3D
var _mesh: MeshInstance3D
var _reveal_on: bool = false
var _thermal_amt: float = 0.0
var _tree: AnimationTree
var _pose: AvatarPose
var _ragdoll := AvatarRagdoll.new()
var _arms: AvatarArms              # the pose's: the weapons, and what the hands do
var _weapon: Node3D                 # the one in use
var _kit: Array = [""]             # what the body carries: weapon in use, primary, secondary, finishes
# the weapon after its owner dies: a stick of two points that falls and lies down on its own
var _lets_go: float = 0.0           # seconds after death
var _drop_on: bool = false
var _drop: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])  # a, b, previous a, previous b
var _drop_len: float = 0.5
var _drop_dir: Vector3 = Vector3(0, 0, -1)     # a to b in the weapon's own space
var _drop_age: float = 0.0
var _drop_ray := PhysicsRayQueryParameters3D.new()
var _jets: Node3D
var _unit: float = 1.77
var _areas: Dictionary = {}
var _hit_shapes: Array[CollisionShape3D] = []
var _hit_pos: PackedVector3Array = PackedVector3Array()
var _limb_a: PackedInt32Array = PackedInt32Array()
var _limb_b: PackedInt32Array = PackedInt32Array()

var _dead: bool = false
var _resting: bool = false
var _fresh: bool = true           # the next apply() takes the pose at once, without blending into it
var _state_name: String = ""
var _state_for: float = 0.0       # seconds it has been in it
var _legs_yaw: float = 0.0        # hips relative to the aim, radians
var _legs_world: float = 0.0      # the same in the world
var _legs_spin: float = 0.0        # and how fast they turn
var _stand_yaw: float = 0.0       # where the hips want to face
var _way: float = 0.0             # the way of travel seen from the aim: 0 ahead, + to the right
var _backward: bool = false
var _aside: bool = false
var _walking: bool = false
var _paused: float = 9.0          # seconds since the last step
var _braking: bool = false        # coming to a stop: the feet come down where they are and step home, they do not run on
var _braked: float = 0.0          # seconds since it last began to
var _axis: float = 0.0            # the speed of the steps, below zero backwards
var _steps := Vector3.ZERO        # and as a velocity (world): the body's, evened out
var _place := Vector2.ZERO        # where that is in the blend (see AvatarAnims.place)
var _crouch: float = 0.0
var _sinks: float = 0.0           # how much of the time it takes to get there is over
var _knelt: bool = false
var work_at := Vector3.ZERO       # where on the ground it sets the bomb down or works on it, and the way it faces for that (world)
var work_yaw: float = 0.0
var _busy: bool = false
var _work: float = 0.0            # 0..1 bent over it
var _vel_was := Vector3.ZERO
var _push := Spring3.new(2.36, 0.573)      # the body thrown forward and back by its own starts and stops, metres (world)
var _was_on_floor: bool = true
var _fall_speed: float = 0.0
var _recoil: float = 0.0
var _recoil_v: float = 0.0
# a shot that did not kill: the blow throws these out and they swing back
var _hurt := Spring3.new(2.2, 0.9)      # the chest: tipped back, leaned to its left, turned to its left, radians
var _nod := Spring3.new(2.6, 0.8)        # the head, the same
var _give := Spring3.new(2.0, 0.9)       # the hips: to the left, down, ahead, metres
var _nade_type: String = ""
var _mantle: float = 0.0
var _dip := Vector2.ZERO          # knees giving under a landing, metres, and how fast
const WALL_ROLL := 0.52             ## 30 degrees away from the wall
const ROLL_AT := 0.95               ## metres above the feet
const SLIDE_LEAN := 0.75             ## a slide sits on one leg; the chest is over the weapon, radians
const KNEE_UP := 0.05              ## metres the kneeling take is lifted: its knee was in the floor
var _tick: int = 0
var _phase: int = 0
var _anim_dt: float = 0.0
var _frame_sec: float = 1.0 / 60.0     # how long a drawn frame really takes, however slowly the game goes, evened out
var _no_shadow: bool = false
var _wall: float = 0.0
var _roll := Vector2.ZERO         # how far it banks away from a wall and how far its chest leans ahead, radians, and how fast
var _lean := Vector2.ZERO
var _ik: float = 1.0
var _slide_fx: float = 0.0
var _jet_power: float = 0.0
var _combat: float = 1.0
var _still: float = 1.0
var _cycle: float = 0.0           # where the legs are in their pair of steps
var _since_fire: float = 9.0
var _showcase: bool = false
var _glint: MeshInstance3D
var _shade: MeshInstance3D
var _eyes: bool = false
var _levels: Array = []
var _level: int = 0
var least_level: int = 0     ## never drawn finer than this, however near: a group with one of them in front

static var _level_cache: Dictionary = {}
## Body detail: full, then at most this many triangles from this many metres (as seen at the normal field of view).
const LEVEL_TRIS: Array[int] = [1000000, 10000, 5200, 2600]
const LEVEL_FROM: Array[float] = [0.0, 4.5, 9.0, 28.0]
const SHADOW_LEVEL := 4
const SHADOW_TRIS := 1300
var _glint_now: float = 0.0
var _scope_held: float = 0.0
var _lens_local := Vector3.ZERO

## Team of whoever is looking (the local player). Only the other side sees a scope glint. "" = everyone does.
static var viewer_team: String = ""
static var _glint_mesh: QuadMesh
const GLINT_CONE := deg_to_rad(25.0)

static var _scene_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _glow_cache: Dictionary = {}   # and what the thermal sight sees on it
static var _jet_mesh: Mesh
static var _jet_mat: ShaderMaterial
static var _reveal_mat := _over(REVEAL_SHADER)
static var _warmed: bool = false
var _warm: int = 0                        # frames left of being drawn wherever it stands (see _warm_up)

static var movie_dt: float = -1.0         ## trailer renders only: the length of one drawn frame, instead of the clock's

static func create(parent: Node3D, id: String, p_skin: String, p_team: String, p_first_person: bool = false) -> Avatar:
	var a := Avatar.new()
	a.name = "Avatar"
	a.combatant_id = id
	a.team = p_team
	a.skin = p_skin
	a.first_person = p_first_person
	parent.add_child(a)
	return a

## A body for a menu or a line-up: stands by itself in the fighting stance, no hit shapes, facing +Z.
## `accent` picks the side by its colour.
static func showcase(parent: Node3D, p_skin: String, accent: Color = Color.WHITE, weapon_id: String = "peregrine") -> Avatar:
	var side := "attack"
	var best := 9.0
	for t: String in ["attack", "defense"]:
		var c: Color = TEAM_COLORS[t]
		var d := Vector3(c.r - accent.r, c.g - accent.g, c.b - accent.b).length()
		if d < best:
			best = d
			side = t
	var a := Avatar.create(parent, "showcase", p_skin, side, false)
	a.rotation.y = PI
	a.state.weapon_id = weapon_id
	a.set_hit_enabled(false)
	a._showcase = true
	return a

func _ready() -> void:
	add_to_group(&"avatars")
	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)
	_tree = AnimationTree.new()
	_tree.name = "Anim"
	_tree.add_animation_library(&"op", AvatarAnims.library())
	_tree.tree_root = AvatarAnims.tree()
	# the tree is stepped by hand from _apply, so a far body can be posed less often than it is drawn
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_phase = get_instance_id() % 6
	add_child(_tree)
	_build_hit_areas()
	set_skin(skin)

# ------------------------------------------------------------------ skin, team, weapon

func set_skin(p_skin: String) -> void:
	if not SKINS.has(p_skin):
		p_skin = "radar" if team == "defense" else "veto"
	skin = p_skin
	if _model != null:
		_tree.active = false
		_model.queue_free()
		_weapon = null
		_kit = [""]
	if not _scene_cache.has(skin):
		_scene_cache[skin] = load("res://assets/models/characters/%s.glb" % skin)
	_model = (_scene_cache[skin] as PackedScene).instantiate()
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	_mesh = _model.find_children("*", "MeshInstance3D", true, false)[0]
	_unit = HEAD_HEIGHT / _skeleton.get_bone_global_rest(_skeleton.find_bone("Head")).origin.y
	_model.scale = Vector3.ONE * _unit
	_model.rotation.y = PI  # the rig faces +Z, the game looks down -Z
	_pivot.add_child(_model)
	_mesh.set_surface_override_material(0, _body_material(skin, _mesh))
	_mesh.extra_cull_margin = 1.2
	# detail levels are chosen here by distance and zoom (see _levels_for), not by the engine
	_mesh.lod_bias = 100.0
	if not _level_cache.has(skin):
		_level_cache[skin] = _levels_for(_mesh.mesh as ArrayMesh)
	_levels = _level_cache[skin]
	_level = 0
	# the body itself casts no shadow: a body of a few thousand triangles, never seen, casts it instead
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.visible = not first_person
	_shade = MeshInstance3D.new()
	_shade.name = "Shadow"
	_shade.mesh = _levels[SHADOW_LEVEL]
	_shade.skin = _mesh.skin
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shade.extra_cull_margin = 1.2
	_shade.lod_bias = 100.0
	_mesh.get_parent().add_child(_shade)
	_shade.skeleton = _shade.get_path_to(_skeleton)
	_pose = AvatarPose.new()
	_pose.name = "Pose"
	_skeleton.add_child(_pose)
	_pose.unit = _unit
	_pose.thick = 0.75 * float(AvatarHolds.THICK.get(skin, 0.0))
	_pose.ragdoll = _ragdoll
	_pose.clock = float(get_instance_id() % 97)
	_arms = _pose.arms
	_bind_hits()
	_pose.bind()
	_build_jets()
	_skeleton.skeleton_updated.connect(_after_pose)
	_tree.root_node = _tree.get_path_to(_model)
	_tree.active = not _dead
	set_team(team)

func set_team(p_team: String) -> void:
	team = p_team
	if _mesh != null and not MatchManager.dedicated:
		_mesh.set_instance_shader_parameter(&"team_color", TEAM_COLORS.get(team, TEAM_COLORS["ffa"]))

## Draws the body's outline through walls (Tracker). `color` is how the viewer should see this player.
func set_revealed(on: bool, color: Color = Color("#ff5b45")) -> void:
	if _mesh == null:
		return
	_reveal_on = on
	if not MatchManager.dedicated:
		_mesh.set_instance_shader_parameter(&"reveal_color", color)
	_sync_overlay()

## Glaz-style thermal highlight (M95 .50): draws over smoke puffs, occluded by solid walls.
func set_thermal(strength: float) -> void:
	if _mesh == null:
		return
	_thermal_amt = clampf(strength, 0.0, 1.0)
	if not MatchManager.dedicated:
		_mesh.set_instance_shader_parameter(&"thermal_strength", _thermal_amt)
	_sync_overlay()

func _sync_overlay() -> void:
	if _mesh == null:
		return
	if _reveal_on:
		_mesh.material_overlay = _reveal_mat
	elif _thermal_amt > 0.01:
		_mesh.material_overlay = _glow_cache[skin]
	else:
		_mesh.material_overlay = null

static func _over(shader: Shader, above: int = 0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.render_priority = above
	return m

## The driver builds a shader the first time something is drawn with it, and that frame waits: the first sight of an enemy cost up to a second and
## more. So in the first frames of a match, behind the loading picture, its first body is drawn wherever it stands, and on it, too faint to see, what
## can come over it: the thermal sight and the outline through walls. All eight are made alike, so one does for them all.
func _warm_up() -> void:
	if first_person or _showcase or MatchManager.dedicated or not is_visible_in_tree() or get_viewport().disable_3d:
		return
	if not _warmed:
		_warmed = true
		_warm = 3
	_warm -= 1
	for g: GeometryInstance3D in _model.find_children("*", "GeometryInstance3D", true, false):
		g.custom_aabb = AABB(Vector3.ONE * -9999.0, Vector3.ONE * 19998.0) if _warm > 0 else AABB()
	if _warm > 0:
		_mesh.set_instance_shader_parameter(&"reveal_color", Color.BLACK)      # (it is added to the picture; the thermal sight is at nothing)
		_mesh.material_overlay = _reveal_mat if _warm == 1 else _glow_cache[skin]
	else:
		_sync_overlay()

static func _body_material(p_skin: String, mesh: MeshInstance3D) -> ShaderMaterial:
	if _mat_cache.has(p_skin):
		return _mat_cache[p_skin]
	var src := mesh.mesh.surface_get_material(0) as BaseMaterial3D
	var sk := mesh.get_parent() as Skeleton3D
	var m := ShaderMaterial.new()
	m.shader = BODY_SHADER
	m.set_shader_parameter(&"albedo_tex", src.albedo_texture)
	m.set_shader_parameter(&"normal_tex", src.normal_texture)
	m.set_shader_parameter(&"rm_tex", src.roughness_texture)
	var arms := PackedFloat32Array()
	for b: String in ["LeftShoulder", "LeftUpperArm", "RightShoulder", "RightUpperArm"]:
		arms.append(sk.find_bone(b))
	arms.resize(8)
	for i in range(4, 8):
		arms[i] = -1.0
	m.set_shader_parameter(&"arm_bones", arms)
	var chest := PackedFloat32Array([sk.find_bone("UpperChest"), sk.find_bone("Chest"), -1.0, -1.0])
	m.set_shader_parameter(&"chest_bones", chest)
	m.set_shader_parameter(&"far_bones", PackedFloat32Array([sk.find_bone("Spine"), sk.find_bone("Hips"), sk.find_bone("Neck"), sk.find_bone("Head")]))
	m.set_shader_parameter(&"unit", HEAD_HEIGHT / sk.get_bone_global_rest(sk.find_bone("Head")).origin.y)
	var limbs := PackedFloat32Array()
	for b: String in ["LeftUpperArm", "LeftLowerArm", "LeftHand", "RightUpperArm", "RightLowerArm", "RightHand"]:
		limbs.append(sk.find_bone(b))
	m.set_shader_parameter(&"limb_bones", limbs)
	var head_keep := PackedFloat32Array()
	for b: String in ["Neck", "Head", "LeftHand", "RightHand"]:
		head_keep.append(sk.find_bone(b))
	m.set_shader_parameter(&"head_bones", head_keep)
	m.set_shader_parameter(&"bulk", float(SKIN_BULK.get(p_skin, 0.0)))
	m.set_shader_parameter(&"rough", CLOTH[p_skin][0])
	m.set_shader_parameter(&"tone", CLOTH[p_skin][1])
	_mat_cache[p_skin] = m
	_glow_cache[p_skin] = _over(THERMAL_SHADER, 20)
	for shape: StringName in [&"limb_bones", &"head_bones", &"bulk", &"unit"]:
		_glow_cache[p_skin].set_shader_parameter(shape, m.get_shader_parameter(shape))
	return m

## What the body has on it: the weapon in its hands and, on the back and at the hip, the others it owns.
func _carry(id: String, primary: String, secondary: String, finish: String, finishes: Dictionary) -> void:
	var kit := [id, primary, secondary, finish, finishes]
	if _kit == kit and is_instance_valid(_weapon):
		return
	_kit = kit
	var kept: Array[AvatarKit.Gun] = []
	var gun: AvatarKit.Gun = null
	for want: String in ([id] if first_person else [id, primary, secondary]):
		if want == "" or kept.any(func(g: AvatarKit.Gun) -> bool: return g.id == want) or (WeaponDB.get_spec(want).get("slot", "") == "melee" and want != id):
			continue
		var g: AvatarKit.Gun = null
		var worn: String = finish if want == id else finishes.get(want, "")
		for have in _arms.guns:
			if have.key == want + ":" + worn and is_instance_valid(have.node) and not have.node.top_level:
				g = have
		if g == null:
			g = AvatarKit.gun(want, worn)
			_skeleton.add_child(g.node)
			g.node.visible = not _eyes
			if want == id and not _fresh:
				g.mover.come_from_below()
		kept.append(g)
		if want == id:
			gun = g
	if gun != _arms.gun:
		_arms.old = _arms.gun if not _fresh and _arms.gun != null and is_instance_valid(_arms.gun.node) else null
		_arms.gun = gun
		_arms.swap = 0.0 if not _fresh else 9.0
		_arms.swap_sec = float(gun.spec.get("draw_block", 0.5))
		_arms.shot = -1.0
		_arms.stroke = -1.0
	for g in _arms.guns:
		if not kept.has(g) and is_instance_valid(g.node):
			if g == _arms.old:      # not a thing it keeps: gone once the hand has put it away, see _apply
				kept.append(g)
			else:
				g.node.queue_free()
	_arms.guns = kept
	_weapon = gun.node
	_lens_local = gun.eye + Vector3(0, 0, -0.32)      # the scope's front glass
	_weapon_detail()

# ------------------------------------------------------------------ per frame

func apply(s: AvatarState) -> void:
	var t0 := Time.get_ticks_usec()
	_apply(s)
	cost_usec += Time.get_ticks_usec() - t0

func _apply(s: AvatarState) -> void:
	state = s
	if _model == null or _resting:
		return
	var dt := (minf(get_process_delta_time(), 0.05) if movie_dt < 0.0 else movie_dt) * _tempo()
	if dt <= 0.0 and not _fresh:
		return
	if not s.alive:
		if not _dead:
			die(Vector3.ZERO, "chest", "")
		return
	if _dead:
		respawn()
	_carry(s.weapon_id, s.primary_id, s.secondary_id, s.weapon_finish, s.finishes)
	if _warm > 0 or not _warmed:
		_warm_up()
	var kills: float = SkinCatalog.showcase(Time.get_ticks_msec() * 0.001) if _showcase else float(MatchManager.shown(combatant_id).get("kill_streak", 0))
	for g in _arms.guns:
		SkinCatalog.feed(g.node, kills)
	var fresh := _fresh
	_fresh = false
	if fresh:
		# back from nowhere: a whole second passes at once, so every blend is where it belongs and nothing glides in
		dt = 1.0
		_was_on_floor = s.on_floor
		_fall_speed = 0.0
		_recoil = 0.0
		_recoil_v = 0.0
		_unhurt()
		_dip = Vector2.ZERO

	# --- the legs: which way they go, and how long and how quick the steps are
	var hv := Vector3(s.velocity.x, 0.0, s.velocity.z)
	var speed := hv.length()
	var busy := s.planting or s.defusing
	var kneels := busy and (_crouch > 0.9 or fresh)      # it goes down through a crouch, and gets up through one
	var grounded := s.on_floor and not s.sliding and not kneels and s.wall_run == 0 and not s.mantling
	var on_wall := s.wall_run != 0
	var airborne := not grounded and not s.sliding and not kneels and not on_wall
	var stops := false
	var lost := _steps.length() - hv.dot(_steps.normalized())      # of its speed, along the way it went
	var stumbled := false
	_braked += dt
	if speed > 0.45 and (lost < 0.5 or hv.dot(_steps) <= 0.0):
		stumbled = _braking and lost < 0.5 and _braked < STUMBLE
		_braking = false
	elif speed < 2.8 and lost > 1.0 and not _braking:
		_braking = true
		_braked = 0.0
		stops = grounded
		_dip.y += SINKS if grounded else 0.0
	var sets_off := speed > 0.45 and not _braking and not stumbled and (_pose.standing or _paused > 0.25)
	_steps = hv if fresh or sets_off else hv.lerp(_steps, exp(-dt / EVEN))
	var pace := _steps.length()
	var walked := _walking
	_walking = (grounded or on_wall) and pace > 0.45
	if walked and grounded and not _walking and not _braking:      # it came to rest so slowly that it never braked
		_braking = true
		_braked = 0.0
		stops = true
	_paused = 0.0 if _walking else _paused + dt
	var fwd := Vector3(-sin(s.aim_yaw), 0.0, -cos(s.aim_yaw))
	var right := Vector3(cos(s.aim_yaw), 0.0, -sin(s.aim_yaw))
	if busy and not _busy:
		_find_work(s)
	elif _busy and not busy:
		_arms.swap = 0.0
		_arms.fetches = true
	_busy = busy
	_work = move_toward(_work, 1.0 if busy else 0.0, dt / 0.4)
	var square := s.aim_yaw - deg_to_rad(_arms.gun.hold["stand"][0]) * (1.0 - _crouch) if not busy else work_yaw
	if _walking and not (_braking and _braked >= 0.08):
		_way = atan2(_steps.dot(right), _steps.dot(fwd))
		# there are steps ahead, back and to a side, and never half of one and half of another: the hips turn by what is left of the way
		_aside = not on_wall and absf(absf(_way) - PI * 0.5) < (SIDEWAYS + 0.12 if _aside else SIDEWAYS)      # (and it does not waver between two)
		_backward = not _aside and absf(_way) > (1.75 if on_wall and not _backward else PI * 0.5)
		var turn := clampf(_way - signf(_way) * (PI * 0.5 if _aside else (PI if _backward else 0.0)), -1.25, 1.25)
		# to the left no further than the waist can turn back under a weapon at the right shoulder
		_stand_yaw = s.aim_yaw - maxf(turn, _arms.chest_turn - AvatarPose.WAIST)
	elif s.sliding and speed > 1.0:
		_stand_yaw = s.aim_yaw - clampf(atan2(hv.dot(right), hv.dot(fwd)), -1.2, 1.2)      # feet first, wherever the aim goes
	elif not grounded:
		_stand_yaw = _legs_world if airborne else (work_yaw if kneels else s.aim_yaw)
	elif _braked >= 0.08 and _braked < 0.25 or absf(wrapf(square - _stand_yaw, -PI, PI)) > TURN_AT:
		_stand_yaw = square      # a stop brings the feet into the stance; so does an aim that has gone too far round
	var face := _stand_yaw + (0.0 if _walking else wrapf(square - _stand_yaw, -PI, PI) * 0.35)
	var round_left := AvatarPose._fades(Vector2(wrapf(_legs_world - face, -PI, PI), _legs_spin), 22.0 if _walking else 17.0, dt)
	_legs_world = face + round_left.x
	_legs_spin = round_left.y
	var round_ := lerpf(1.3, PI, _work)      # whoever works on the bomb may look over a shoulder
	_legs_yaw = clampf(wrapf(_legs_world - s.aim_yaw, -PI, PI), -round_, round_)
	_legs_world = s.aim_yaw + _legs_yaw
	_pose.turns = wrapf(face - _legs_world, -PI, PI)
	_knelt = busy or (_knelt and _crouch > 0.0)
	_sinks = move_toward(_sinks, 1.0 if busy or ((grounded or airborne) and s.stance == AvatarState.CROUCH) else 0.0, dt / (0.28 if _knelt else 0.17))
	_crouch = smoothstep(0.0, 1.0, _sinks)      # (its weight leaves from rest and comes to rest)
	# to the right and ahead of the hips as they are; the steps are turned by what these are not round yet
	var now := _steps.rotated(Vector3.UP, -_legs_world)
	var along := Vector2(now.x, -now.z)
	_axis = pace * (-1.0 if _backward else 1.0)
	var to := AvatarAnims.place(Vector2(signf(_way) * pace, 0.0) if _aside else Vector2(0.0, _axis)) if _walking and not _braking else (_place if airborne else Vector2.ZERO)      # (a short drop goes on with the step it was in)
	_place = to if fresh or stops or stumbled or sets_off and _walking else _place.move_toward(to, dt * SHIFTS)
	var low := AvatarAnims.place_low(_place)
	var cadence := 1.0
	var stride := 1.0
	var catches_up := 1.0
	var covered := 1.0
	if _walking and not _braking:
		var one := AvatarAnims.cycle(_place, false).lerp(AvatarAnims.cycle(low, true), _crouch)
		var covers := Vector2(one.x, one.y)
		var far := covers.length()
		_pose.weighs = one.z * 0.5
		if far > 0.02:
			var sideways := absf(covers.x) / (absf(covers.x) + absf(covers.y))
			cadence = _steps_at(pace) * (1.0 + maxf(0.12 * s.ads, lerpf(0.15 if _backward else 0.0, 0.25, sideways)) + 0.2 * _crouch)
			stride = clampf(pace / (cadence * far), 0.5, 1.7)
			catches_up = clampf(speed / pace, 0.5, 1.6)      # what the evened-out speed lacks the steps make good by coming sooner
			cadence = clampf(pace / (stride * far), 0.4, 2.6) * catches_up * clampf(1.0 + _pose.late * 2.0, 0.8, 1.6)
			covered = far * stride
			_pose.going = Vector3(-covers.x, 0.0, covers.y) / far
			var off_by := covers.angle_to(along)
			off_by *= 1.0 - smoothstep(1.0, 2.4, absf(off_by))      # (more only for a moment, while the blend is on its way to the other side)
			_pose.warp = off_by if sets_off or fresh else move_toward(_pose.warp, off_by, dt * 10.0)
	elif airborne:
		cadence = 0.0
	else:
		_pose.warp = lerpf(_pose.warp, 0.0, 1.0 - exp(-dt * 10.0))

	# --- which movement
	var was := _state_name
	var slid := was.begins_with("slide")
	var flew := was == "jump_start" or was == "air"
	_state_for += dt
	if kneels:
		_state_name = "plant"
	elif s.sliding:
		if not slid:
			_state_name = "slide_left" if _pose.leads() == 0 else "slide"
	elif airborne:
		if not flew:
			_state_name = "jump_start" if s.velocity.y > 3.0 else "air"
		elif _state_for > 0.22:
			_state_name = "air"
	elif not flew and not (was == "land" and _state_for < 0.42) or _walking:
		_state_name = "move"
	else:
		_state_name = "land"      # on the spot
	var cuts := _state_name != was
	var stands_on := -1
	if cuts:
		_state_for = 0.0
		_tree.set(&"parameters/state/transition_request", _state_name)
	_tree.set(&"parameters/stand/blend_position", _place)
	_tree.set(&"parameters/crouch/blend_position", low)
	_tree.set(&"parameters/low/blend_amount", _crouch)
	_tree.set(&"parameters/gait/scale", cadence)
	if stops:
		cuts = true
	elif stumbled:
		cuts = true
		stands_on = 1 if absf(_cycle - 0.5) < 0.25 else 0
	elif _walking and sets_off:
		# Only a body whose feet stood still is given a place in the cycle to start from: the one that fits where they stand.
		# One that moves is never taken out of its step. Out of the air it is the foot that reaches for the ground, out of a
		# slide the leg that is stretched ahead
		var first := _pose.first_step(_steps / pace, _aside, covered)
		if grounded and _pose.feet_ik > 0.9:
			_dip.y += SINKS
		if _pose.hanging or slid:
			first = 0.86 if _pose.lead() == 0 else 0.36
		cuts = true
		stands_on = 1 if absf(first - 0.5) < 0.25 else 0
		_tree.set(&"parameters/move/seek_request", first)
		_cycle = first
	if cuts and not fresh:
		_pose.cut(stands_on, 14.0 if slid else (17.0 if s.sliding else 24.0))      # (down on one leg and up again it takes a moment longer)

	# --- landing
	if not s.on_floor:
		_fall_speed = maxf(_fall_speed, -s.velocity.y)
	elif not _was_on_floor:
		_dip.y += clampf(_fall_speed - 3.0, 0.0, 14.0) * 0.47      # the knees give, deeper for a harder landing, and push up again
		if FXManager.instance != null and _fall_speed > 3.0:
			FXManager.instance.land_dust(global_position, _pose.ground_look_l, clampf(_fall_speed / 12.0, 0.25, 1.0))
		_fall_speed = 0.0
	_was_on_floor = s.on_floor
	_dip = AvatarPose._fades(_dip, 9.0, dt)
	_dip.x = clampf(_dip.x, -0.03, 0.42)

	# --- timers
	var hold: Dictionary = _arms.gun.hold
	var kick := _arms.kicks()
	_recoil_v += (-_recoil * kick[4] * kick[4] - _recoil_v * 2.0 * kick[5] * kick[4]) * dt
	_recoil = clampf(_recoil + _recoil_v * dt, -0.3, 1.3)
	_since_fire += dt
	_arms.swap += dt
	_arms.fetches = _arms.fetches and _arms.swap < _arms.swap_sec
	if _arms.old != null and _arms.swap > _arms.swap_sec:
		if not _kit.has(_arms.old.id):
			_arms.guns.erase(_arms.old)
			_arms.old.node.queue_free()
		_arms.old = null
	if _arms.shot >= 0.0:
		_arms.shot += dt
		if _arms.shot > _arms.cycle + 0.1:
			_arms.shot = -1.0
	if s.reloading:
		var step := "reload" if s.reload_stage == "" else "reload_" + s.reload_stage
		if step != _arms.reload_move or (step == "reload_shell" and s.rounds != _arms.rounds):
			_arms.reload = 0.0
		_arms.reload_move = step
		_arms.reload_sec = maxf(0.6, float(_arms.gun.spec.get("reload_time", 2.4))) if s.reload_stage == "" else float(_arms.gun.spec["reload_start" if s.reload_stage == "port" else step])
		_arms.reload = minf(_arms.reload_sec, maxf(_arms.reload, 0.0) + minf(dt, 0.05))
	else:
		_arms.reload = -1.0
	_arms.charge = s.charge
	if _arms.throw_at >= 0.0:
		_arms.throw_at += dt
		if _arms.throw_at > 0.42:
			_arms.throw_at = -1.0
	if _arms.stroke >= 0.0:
		_arms.stroke += dt * _arms.stroke_rate()
		if _arms.stroke > 0.5:
			_arms.stroke = -1.0
	_hold_bomb(s.planting)
	_hold_nade(s.nade if _arms.throw_at < 0.0 or _arms.throw_at > 0.2 else _nade_type)
	var give := _give.step(Vector3.ZERO, dt)
	_mantle = move_toward(_mantle, 1.0 if s.mantling else 0.0, dt * (12.0 if s.mantling else 5.0))
	_roll = AvatarPose._eases(_roll, -WALL_ROLL * s.wall_run, 15.0, dt)
	# posture: a fighter's on the ground, never a parade stand. The clips stand upright; every lean is added here
	var sprint := s.sprinting and speed > 6.0
	_combat = move_toward(_combat, (0.45 if s.stance == AvatarState.CROUCH else (0.6 if sprint else 1.0)) if grounded else 0.0, dt * 5.0)
	_still = move_toward(_still, 1.0 if (grounded and speed < 0.4 and s.stance != AvatarState.CROUCH) else 0.0, dt * 4.0)
	var going := clampf(absf(_axis) / 4.4, 0.0, 1.0)
	var lean_target := 0.0
	if s.sliding:
		lean_target = SLIDE_LEAN
	elif grounded or airborne:
		lean_target = lerpf(lerpf(0.17, 0.08 if _backward else 0.26, going), 0.56, _crouch)
		if sprint:
			lean_target = 0.33
	if s.thrusting:
		lean_target = 0.34
	elif s.mantling:
		lean_target = 0.45
	elif on_wall:
		lean_target = 0.24
	elif airborne:
		lean_target += clampf(-s.velocity.y * 0.012, -0.08, 0.15)
	_lean = AvatarPose._eases(_lean, lean_target, 13.0, dt)
	_ik = move_toward(_ik, 1.0 if grounded or airborne or on_wall else 0.0, dt * 6.0)
	# how the weapon is held: flat out, on the move, at rest, or up when there is a reason for it
	var working := s.reloading or s.charge > 0.0 or s.ads > 0.0 or _since_fire < 1.6 or _arms.shot >= 0.0 or _arms.swap < _arms.swap_sec + 0.4      # both hands are needed
	var flat_out := s.sprinting and (s.on_floor or _paused < 0.3) and s.ads < 0.1 and not s.sliding and not s.reloading and not on_wall and _since_fire > 0.35 and _arms.shot < 0.0
	var use := "up"
	if s.reloading and (_arms.reload < 0.66 * _arms.reload_sec if s.reload_stage == "" else s.reload_stage != "end"):
		use = "work"
	elif s.nade != "" or _arms.throw_at >= 0.0 or (s.wall_run > 0 and not working):
		use = "aside"
	elif s.wall_run < 0 and not working:
		use = "wall"
	elif flat_out:
		use = "sprint"
	elif working or s.sliding or _crouch > 0.5:
		use = "up"
	elif speed > 2.0 or not grounded:
		use = "run"
	else:
		use = "ready"
	_arms.goal = hold[use]
	_arms.rounds = s.rounds
	_arms.feels_wall = move_toward(_arms.feels_wall, 0.0 if working else float(s.wall_run), dt * 6.0)
	# the climb: the body is drawn where the player is, always; only the pose is made for it. A free hand goes for the edge while the body still flies at it
	if working or not (airborne or s.mantling):
		_pose.mantle_edge = Vector3.ZERO
	elif _pose.mantle_edge == Vector3.ZERO or (speed > 0.5 and not s.mantling):
		_pose.mantle_edge = _find_edge(s)
	_pose.steady = lerpf(_pose.steady, {"up": 0.45, "work": 0.4, "ready": 0.2}.get(use, 0.15 if not _arms.one_hand else 0.0), 1.0 - exp(-dt * 8.0))
	_arms.quick = float(hold["quick"][0 if working else 1])      # (it snaps up to be fired, not because its owner ducks or slides)
	_arms.one_hand = hold.has("one") and not busy and use == "sprint"
	_arms.going = move_toward(_arms.going, clampf(speed / 4.9, 0.0, 1.0) * (1.5 if flat_out else 1.0) if _walking else 0.0, dt * 5.0)

	# its own weight: the hips and chest are thrown into every start and stop, and swing back
	var acc := ((hv - _vel_was) / dt).limit_length(35.0) if grounded and not fresh else Vector3.ZERO
	_vel_was = hv
	if fresh:
		_push.snap(Vector3.ZERO)
	var push := _push.step(acc * 0.0042, dt)

	# --- hand the numbers to the pose solver
	_pivot.global_basis = Basis(Vector3.UP, s.aim_yaw + _legs_yaw) * Basis(Vector3(0, 0, -1), _roll.x)
	# the lean on a wall turns about the hips, which stay where the player is: the feet swing out to the wall
	_pivot.position = Vector3(0, ROLL_AT, 0) - _pivot.basis * Vector3(0, ROLL_AT, 0)
	_pose.at_work = smoothstep(0.0, 1.0, _work)
	# where it aims as its own body has it: banked away from a wall it turns and raises everything for that
	var aim := Basis(Vector3.FORWARD, -_roll.x) * Basis(Vector3.UP, -_legs_yaw) * Basis(Vector3.RIGHT, clampf(s.aim_pitch, -1.35, 1.35)) * Vector3.FORWARD
	_pose.twist = (wrapf(atan2(-aim.x, -aim.z) + _legs_yaw, -PI, PI) - _legs_yaw) * (1.0 - _pose.at_work)
	_pose.pitch = asin(clampf(aim.y, -1.0, 1.0))
	_pose.bank = _roll.x
	_arms.bench = (_skeleton.global_transform.affine_inverse() * work_at) * _unit
	_pose.clock += minf(dt, 0.05)
	_pose.dt = _anim_dt + dt
	_pose.ads = s.ads
	_pose.lean = _lean.x + deg_to_rad(hold["stand"][1]) * _combat + push.dot(fwd) * 1.7 + _dip.x * 1.2
	_pose.side_lean = push.dot(right) * 1.7
	_pose.grounded = grounded
	_pose.feet_ik = _ik
	# what a wall or a second push does to a body in the air at once its legs do a moment later
	var takes := 1.0 - exp(-dt * 12.0) if _pose.hanging else 1.0
	_pose.rise = lerpf(_pose.rise, s.velocity.y if not s.mantling else 0.0, takes)
	_pose.dash = lerpf(_pose.dash, clampf((-speed if absf(_way) > 1.7 else speed) / 6.5, -1.0, 1.0) if speed > 0.45 else 0.0, takes)
	_pose.hanging = airborne
	_pose.thrust = move_toward(_pose.thrust, 1.0 if s.thrusting else 0.0, dt * 5.0)
	_pose.tuck = _crouch
	_pose.standing = grounded and (_paused >= 0.08 or _braking)
	_pose.speed = speed
	_pose.stride = stride
	_pose.lift = lerpf(1.0, clampf(stride, 0.8, 1.1), 0.6)
	# the clips have the hips where they belong; whoever stands has his knees soft
	_pose.drop = lerpf(0.06 - 0.02 * _crouch, 0.0, going) * _ik + 0.06 * absf(_wall) + _dip.x + float(hold["stand"][2]) * _combat + give.y - KNEE_UP * _work * (1.0 - _ik)
	_pose.back = -lerpf(0.15, 0.22, going) * _crouch
	_pose.shift = Basis(Vector3.UP, -(s.aim_yaw + _legs_yaw + PI)) * push + Vector3(sin(_pose.clock * 0.9) * 0.018 * _still, 0.0, -0.05 * _still) \
		+ Basis(Vector3.UP, -_legs_yaw) * Vector3(give.x, 0.0, give.z)
	_pose.recoil = _recoil
	_pose.hurt = _hurt.step(Vector3.ZERO, dt)
	_pose.nod = _nod.step(Vector3.ZERO, dt)
	_pose.mantle = _mantle
	_wall = move_toward(_wall, float(s.wall_run), dt * 6.0)
	_pose.wall = _wall
	_pose.free_arms = busy
	_pose.combat = _combat
	_pose.still = _still

	# --- effects the body makes by itself
	var fx := FXManager.instance
	_jet_power = move_toward(_jet_power, 1.0 if s.thrusting else 0.0, dt * (14.0 if s.thrusting else 5.0))
	if _jets != null:
		_jets.visible = _jet_power > 0.02 and not first_person
		if _jets.visible and not MatchManager.dedicated:
			for j: GeometryInstance3D in _jets.get_children():
				j.set_instance_shader_parameter(&"power", _jet_power * randf_range(0.85, 1.1))
	if fx != null:
		if s.thrusting:
			fx.thrust_wash(_jets.global_position if _jets != null else global_position + Vector3(0, 1.2, 0), minf(dt, 0.05))
		if _walking and speed > 1.5:
			for foot in 2:
				if _pose.stepped & (1 << foot):
					fx.step_dust(_pose.foot_world(foot), _pose.ground_look_l if foot == 0 else _pose.ground_look_r, clampf(speed / 7.6, 0.3, 1.0))
		if s.sliding and s.on_floor:
			_slide_fx -= dt
			if _slide_fx <= 0.0:
				_slide_fx = 0.03
				fx.slide_scrape(global_position + hv.normalized() * 0.3, hv, _pose.ground_look_l)
	_pose.stepped = 0

	# --- what a far body may skip: its shadow, and being posed on every single frame
	_tick += 1
	var view := get_viewport().get_camera_3d()
	_update_glint(dt, view)
	var dist := view.global_position.distance_to(global_position) if view != null else 0.0
	var seen := dist * tan(deg_to_rad(view.fov) * 0.5) / 0.767 if view != null else 0.0      # as the eye has it: zoom counts
	if movie_dt >= 0.0:
		seen = 0.0      # a film has the time: the finest body, posed on every frame
	var no_shadow := dist > (FAR_SHADOW - 5.0 if _no_shadow else FAR_SHADOW)
	if no_shadow != _no_shadow and not first_person:
		_no_shadow = no_shadow
		_shade.visible = not no_shadow
	# full detail only close up or through a scope
	if view != null and not first_person:
		var from := seen * (1.0 if GameConfig.graphics_quality != "low" else 1.6)
		var want := _level
		while want < LEVEL_FROM.size() - 1 and from > LEVEL_FROM[want + 1] * 1.08:
			want += 1
		while want > 0 and from < LEVEL_FROM[want] * 0.92:
			want -= 1
		want = maxi(want, least_level)
		if want != _level:
			_level = want
			_mesh.mesh = _levels[want]
			_weapon_detail()
	_pose.near = seen < POSE_MID
	_pose.fingers()
	_anim_dt += dt
	# so many frames share one pose, by the clock and not by the frame, so a fast screen costs no more; bodies take turns
	_frame_sec = lerpf(_frame_sec, get_process_delta_time() / maxf(Engine.time_scale, 0.001), 0.1) if not fresh else 1.0 / 60.0
	var rate := 120.0 if seen < POSE_NEAR else (60.0 if seen < POSE_MID else 25.0)
	var every := 1 if first_person or _showcase or movie_dt >= 0.0 else maxi(1, floori(1.0 / (rate * _frame_sec) + 0.05))
	_pose.keep_pose = every > 1
	_pose.hold_pose = (_tick + _phase) % every != 0 and not fresh
	if fresh:
		_tree.advance(0.01)      # takes the new state in; the step below finishes the change to it
		_pose.snap = true
	if not _pose.hold_pose:
		_tree.advance(_anim_dt)
		_anim_dt = 0.0
		_cycle = fposmod(_tree.get(&"parameters/stand/walk/current_position"), 1.0)
		_pose.step = _cycle
		_arms.step = _cycle

## Up close the full weapon is drawn (about 14,000 triangles), from the middle distance on ARMS's far one (about
## 1,500). Only the far one casts a shadow, and none at all beyond the middle distance.
func _weapon_detail() -> void:
	var far := _level >= 2 or first_person
	for g in _arms.guns:
		for mi: MeshInstance3D in g.near:
			mi.layers = 0 if far else 1
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if first_person or _level <= 1:
			cast = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif _level == 2:
			cast = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for mi: MeshInstance3D in g.far.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = cast

## The model's own coarser versions (made by the importer) as meshes of their own, each with only the points it
## uses, so a far body is cheap to bend as well as to draw. Last entry: the shadow body.
static func _levels_for(full: ArrayMesh) -> Array:
	var out: Array = [full]
	var arrays := full.surface_get_arrays(0)
	var format := full.surface_get_format(0)
	var lods: Array = RenderingServer.mesh_get_surface(full.get_rid(), 0).get("lods", [])
	var wide := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 65535
	var budgets: Array[int] = []
	budgets.assign(LEVEL_TRIS.slice(1))
	budgets.append(SHADOW_TRIS)
	for budget in budgets:
		var best: PackedByteArray
		for l: Dictionary in lods:
			var bytes: PackedByteArray = l["index_data"]
			if bytes.size() / (12 if wide else 6) <= budget:
				best = bytes
				break
		if best.is_empty():
			out.append(out[out.size() - 1])
			continue
		out.append(_compact(arrays, format, best, wide, full))
	return out

static func _compact(arrays: Array, format: int, index_bytes: PackedByteArray, wide: bool, full: ArrayMesh) -> ArrayMesh:
	var count := index_bytes.size() / (4 if wide else 2)
	var remap := PackedInt32Array()
	remap.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	remap.fill(-1)
	var kept := PackedInt32Array()
	var index := PackedInt32Array()
	index.resize(count)
	for i in count:
		var v := index_bytes.decode_u32(i * 4) if wide else index_bytes.decode_u16(i * 2)
		if remap[v] < 0:
			remap[v] = kept.size()
			kept.append(v)
		index[i] = remap[v]
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	var total := remap.size()
	for a in Mesh.ARRAY_MAX:
		var src: Variant = arrays[a]
		if src == null or a == Mesh.ARRAY_INDEX:
			continue
		var per: int = src.size() / total      # 1 for points, 4 for tangents, 4 or 8 for bones and weights
		var dst: Variant = src.duplicate()
		dst.resize(kept.size() * per)
		for k in kept.size():
			for j in per:
				dst[k * per + j] = src[kept[k] * per + j]
		made[a] = dst
	made[Mesh.ARRAY_INDEX] = index
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made, [], {}, format)
	m.custom_aabb = full.get_aabb()
	return m

## The sun in the scope of someone aiming your way. Not a light and not through walls: the quad is depth
## tested and a ray to the viewer is checked. The match's own answer is used when it has one.
func _update_glint(dt: float, view: Camera3D) -> void:
	var scoped := not first_person and state.ads > 0.95 and is_instance_valid(_weapon) \
		and WeaponDB.is_scoped(state.weapon_id)
	_scope_held = _scope_held + dt if scoped else 0.0
	var want := 0.0
	if scoped and view != null:
		var lens: Vector3 = _weapon.global_transform * _lens_local
		if MatchManager.has_method(&"glint_seen") and MatchManager.combatants.has(combatant_id):
			want = float(MatchManager.call(&"glint_seen", MatchManager.local_id, combatant_id))
		elif _scope_held > 0.6 and (viewer_team == "" or team == "ffa" or team != viewer_team):
			var aim := Basis(Vector3.UP, state.aim_yaw) * Basis(Vector3.RIGHT, state.aim_pitch) * Vector3.FORWARD
			var to_view := view.global_position - lens
			var off := aim.angle_to(to_view)
			if off < GLINT_CONE:
				var q := PhysicsRayQueryParameters3D.create(lens, view.global_position, 1)
				if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
					want = smoothstep(0.6, 2.0, _scope_held) * (1.0 - smoothstep(GLINT_CONE * 0.8, GLINT_CONE, off))
		if want > 0.0 or _glint_now > 0.0:
			if _glint == null:
				if _glint_mesh == null:
					_glint_mesh = QuadMesh.new()
					var gm := ShaderMaterial.new()
					gm.shader = load("res://shaders/fx_glint.gdshader")
					_glint_mesh.material = gm
				_glint = MeshInstance3D.new()
				_glint.mesh = _glint_mesh
				_glint.top_level = true
				_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_glint.extra_cull_margin = 4.0
				add_child(_glint)
			_glint.global_position = lens
	_glint_now = move_toward(_glint_now, want, dt * 6.0)
	if _glint != null:
		_glint.visible = _glint_now > 0.004
		if not MatchManager.dedicated:
			_glint.set_instance_shader_parameter(&"amount", _glint_now)

func _process(delta: float) -> void:
	if _showcase:
		state.aim_yaw = global_rotation.y      # the stage turns the body; the stance turns with it
		apply(state)
	delta *= _tempo()
	if _drop_on and is_instance_valid(_weapon) and is_inside_tree():
		_step_drop(minf(delta, 0.033))
	if _dead and _ragdoll.active and not _ragdoll.asleep and is_inside_tree():
		if _arms.held and _ragdoll.age >= _lets_go:
			_drop_weapon(_ragdoll.velocity(AvatarRagdoll.P.WRIST_R) * 0.7)
	if _nade_type == "molly" and is_instance_valid(_arms.nade) and _molly_rag_mat != null and not MatchManager.dedicated:
		var frame := Engine.get_process_frames()
		if frame != _molly_rag_frame:
			_molly_rag_frame = frame
			_molly_rag_mat.set_shader_parameter("now", Time.get_ticks_msec() * 0.001)
		_ragdoll.step(delta, get_world_3d().direct_space_state)
		if _ragdoll.asleep:
			# What a skeleton modifier sets lasts for its own frame only. Switched off, the skeleton is drawn once more in
			# the last pose of the animation, on its feet: so the fallen pose is written into the bones for good first.
			_pose.lie()
			_pose.active = false

## A slowed killcam or replay slows the bodies in it too: their steps, their bolts and their fall.
static func _tempo() -> float:
	return float(MatchManager.playback["speed"]) if MatchManager.playback["active"] else 1.0

## Puts a body away without unmaking it: not drawn, not posed, not hit, no cost. For the bodies of a killcam while
## there is none. A corpse comes back lying as it was, a living body carries on from the next `apply()`.
func set_resting(on: bool) -> void:
	if _model == null or on == _resting:
		return
	_resting = on
	visible = not on
	if on and _dead and _ragdoll.active:
		_pose.lie()      # for good, so it is not seen standing for a frame when it comes back
	_pose.active = not on and not (_dead and _ragdoll.asleep)
	set_process(not on)
	set_hit_enabled(not on and not _dead)
	_fresh = true

static func _steps_at(speed: float) -> float:
	for i in range(1, STEPS.size()):
		if speed <= STEPS[i][0]:
			return remap(speed, STEPS[i - 1][0], STEPS[i][0], STEPS[i - 1][1], STEPS[i][1])
	return STEPS[-1][1]

## The top edge of what is being climbed, in the world: the wall ahead, then the top of it. ZERO if not found.
func _find_edge(s: AvatarState) -> Vector3:
	var space := get_world_3d().direct_space_state
	var flat := Vector3(s.velocity.x, 0, s.velocity.z)
	var dir := flat.normalized() if flat.length() > 0.5 else Basis(Vector3.UP, s.aim_yaw) * Vector3.FORWARD
	var low := global_position + Vector3(0, 0.25, 0)
	var face := space.intersect_ray(PhysicsRayQueryParameters3D.create(low, low + dir * (0.5 + flat.length() * 0.2), 1))
	if face.is_empty():
		return Vector3.ZERO
	var over: Vector3 = (face["position"] as Vector3) + dir * 0.1
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(over + Vector3(0, 1.9, 0), over, 1))
	return Vector3.ZERO if top.is_empty() else Vector3(over.x, top["position"].y, over.z) - dir * 0.1

## Finds the spot to kneel to: ahead, as far as there is room, or where the bomb lies.
func _find_work(s: AvatarState) -> void:
	work_yaw = s.aim_yaw
	var far := 0.42
	var fx := FXManager.instance
	if s.defusing and fx != null and fx.bomb_at() != Vector3.INF:
		var to := fx.bomb_at() - global_position
		if Vector2(to.x, to.z).length() > 0.2:
			work_yaw = atan2(-to.x, -to.z)
			far = clampf(Vector2(to.x, to.z).length(), 0.36, 0.6)
	var ahead := Basis(Vector3.UP, work_yaw) * Vector3.FORWARD
	var space := get_world_3d().direct_space_state
	var low := global_position + Vector3(0, 0.3, 0)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(low, low + ahead * (far + 0.25), 1))
	if not hit.is_empty():
		far = maxf(low.distance_to(hit["position"]) - 0.25, 0.3)
	work_at = global_position + ahead * far + (ahead.cross(Vector3.UP) * 0.05 if s.planting else Vector3.ZERO)      # clear of the front foot
	hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(work_at + Vector3(0, 0.4, 0), work_at - Vector3(0, 0.4, 0), 1))
	if not hit.is_empty():
		work_at = hit["position"]

## Whether it has put the bomb down there, or is about to.
func sets_down() -> bool:
	return _knelt and not _dead

# ------------------------------------------------------------------ events

## `charge`: over 0 for the shot of a weapon charged by holding its trigger.
func fire(charge: float = 0.0) -> void:
	if _dead:
		return
	if _arms.gun != null:
		_arms.fans = _since_fire < float(_arms.gun.spec["cycle_time"]) + 0.25 and state.ads < 0.3
	_since_fire = 0.0
	if _arms.gun == null:
		return
	_arms.railed = charge > 0.0
	_arms.cycle = float(WeaponDB.shot_spec(_arms.gun.id, charge)["cycle_time"])
	_recoil_v += float(_arms.kicks()[4]) * 2.2
	_arms.shot = 0.0
	var fx := FXManager.instance
	if fx != null and not first_person and is_visible_in_tree():      # not from the body the camera looks out of
		fx.muzzle(state.weapon_id, muzzle_transform())

## `heavy`: the right click, told when the arm goes back; the blade lands as long after it as the match has it.
func melee(heavy: bool = false) -> void:
	if _dead or _arms.gun == null:
		return
	_since_fire = 0.0
	_arms.stroke = 0.0
	_arms.heavy = float(WeaponDB.get_spec("knife")["heavy"]["land"]) if heavy else 0.0
	_arms.backhand = not heavy and not _arms.backhand

## The arm goes forward; the throwable leaves the hand 0.20 s later.
func throw_grenade(type: String = "flash") -> void:
	if not _dead:
		_arms.throw_at = 0.0
		_hold_nade(type)

static var _molly_rag_mat: ShaderMaterial
static var _molly_rag_frame := -1

static func _get_molly_rag_mat() -> ShaderMaterial:
	if _molly_rag_mat != null:
		return _molly_rag_mat
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.028
	fn.fractal_octaves = 3
	var noise := NoiseTexture2D.new()
	noise.width = 128
	noise.height = 128
	noise.seamless = true
	noise.noise = fn
	_molly_rag_mat = ShaderMaterial.new()
	_molly_rag_mat.shader = load("res://shaders/fx_flame.gdshader")
	_molly_rag_mat.set_shader_parameter("noise_tex", noise)
	_molly_rag_mat.set_shader_parameter("bright", UtilityTunables.FLAME_BRIGHT)
	return _molly_rag_mat

func _hold_nade(type: String) -> void:
	if type == _nade_type:
		return
	_nade_type = type
	if is_instance_valid(_arms.nade):
		_arms.nade.queue_free()
	_arms.nade = null
	var path := "res://assets/models/weapons/%s.glb" % type
	if type != "" and not first_person and ResourceLoader.exists(path):
		_arms.nade = (load(path) as PackedScene).instantiate()
		_skeleton.add_child(_arms.nade)
		_arms.nade.visible = not _eyes
		if type == "molly" and not MatchManager.dedicated:
			var now := Time.get_ticks_msec() * 0.001
			var mat := _get_molly_rag_mat()
			mat.set_shader_parameter("now", now)
			var quad := QuadMesh.new()
			quad.material = mat
			var sheet := MultiMesh.new()
			sheet.transform_format = MultiMesh.TRANSFORM_3D
			sheet.use_custom_data = true
			sheet.mesh = quad
			sheet.instance_count = 1
			sheet.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(0.062, 0.115, 1.0)), Vector3.ZERO))
			sheet.set_instance_custom_data(0, Color(0.37, now - 0.14, now + 60000.0, 0.0))
			var flame := MultiMeshInstance3D.new()
			flame.name = "RagFlame"
			flame.multimesh = sheet
			flame.position = UtilityTunables.RAG_AT
			flame.extra_cull_margin = 1.0
			flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flame.visible = not _eyes
			_arms.nade.add_child(flame)
			if GameConfig.graphics_quality in ["high", "ultra"]:
				var glow := OmniLight3D.new()
				glow.name = "RagGlow"
				glow.position = UtilityTunables.RAG_AT + Vector3(-0.024, 0.022, 0.0)
				glow.light_color = Color(1.0, 0.50, 0.16)
				glow.omni_range = 0.7
				glow.light_energy = 0.45
				glow.shadow_enabled = false
				glow.visible = not _eyes
				_arms.nade.add_child(glow)

## The bomb it sets down.
func _hold_bomb(on: bool) -> void:
	if on == is_instance_valid(_arms.bomb):
		return
	if not on:
		_arms.bomb.queue_free()
		_arms.bomb = null
		return
	_arms.bomb = Node3D.new()
	var model: Node3D = (load(FXManager.BOMB) as PackedScene).instantiate()
	model.scale = Vector3.ONE * FXManager.BOMB_SIZE
	_arms.bomb.add_child(model)
	model.visible = not _eyes
	_arms.bomb.visible = false
	_skeleton.add_child(_arms.bomb)

## A shot that does not kill. `from_dir`: world direction it was travelling; `amount`: the health it took.
func flinch(from_dir: Vector3, zone: String = "chest", amount: int = 60) -> void:
	if _dead:
		return
	var d := Basis(Vector3.UP, -(state.aim_yaw + PI)) * from_dir.normalized()      # + to the left of where the chest faces, + ahead
	var s := -signf(d.x) if absf(d.x) > 0.2 else (1.0 if hash([combatant_id, zone, amount]) % 2 == 0 else -1.0)      # 1: the left arm or leg
	var much := clampf(amount / 60.0, 0.35, 1.2)
	var hurt := Vector3(-d.z * 0.36, d.x * 0.30, s * 0.20)
	var nod := Vector3(-0.20, d.x * 0.14, 0.0)
	var give := Vector3(d.x * 0.05, 0.035, d.z * 0.06)
	match zone:
		"head":
			hurt *= 0.5
			nod = Vector3(-d.z * 0.60, d.x * 0.50, s * 0.25)
		"stomach":      # folds over it
			hurt = Vector3(-0.50, d.x * 0.12, s * 0.10)
			nod.x = -0.25
			give = Vector3(d.x * 0.06, 0.07, d.z * 0.10)
		"arm":          # that shoulder goes with the shot
			hurt = Vector3(-d.z * 0.14, d.x * 0.22, (-s * d.z + 0.5 * d.x) * 0.45)
		"leg":          # the knee gives way
			hurt = Vector3(-0.20, s * 0.22, 0.0)
			give = Vector3(s * 0.08, 0.15, 0.0)
	_hurt.punch(hurt * much)
	_nod.punch(nod * much)
	_give.punch(give * much)

func _unhurt() -> void:
	for spring: Spring3 in [_hurt, _nod, _give]:
		spring.snap(Vector3.ZERO)

func die(from_dir: Vector3, zone: String = "chest", weapon_id: String = "", impulse: float = 1.0) -> void:
	if _dead or _model == null:
		return
	_dead = true
	set_hit_enabled(false)
	_glint_now = 0.0
	if _glint != null:
		_glint.visible = false
	_tree.active = false
	_hold_nade("")
	_hold_bomb(false)
	if _jets != null:
		_jets.visible = false
	# the corpse stays where it fell even if the controller is moved away
	var where := _pivot.global_transform
	_pivot.top_level = true
	_pivot.global_transform = where
	_ragdoll.start(_pose, state.velocity * 0.7)      # the feet take the rest
	var P := AvatarRagdoll.P
	var dir := from_dir.normalized() if from_dir.length_squared() > 0.001 else Vector3.ZERO
	var power: float = {"shrike": 2.4, "merlin": 3.0, "kestrel": 2.7, "harrier": 5.2, "peregrine": 3.8, "knife": 1.2, "butterfly": 1.2,
		"acor": 2.7, "brecha": 5.4, "virote": 1.8, "estalo": 2.4, "fagulha": 2.6, "molly": 0.4, "bomb": 11.0}.get(weapon_id, 2.0) * impulse
	var body := _skeleton.global_basis.orthonormalized()      # its left, up, and the way it faces
	var chance := absi(hash([combatant_id, weapon_id, zone, global_position.snappedf(0.1)]))      # the same in a killcam
	if zone == "chest" and chance % 10 < 2:
		zone = "stomach"      # (the match knows one trunk only)
	_ragdoll.hit(zone, dir * power, dir.dot(body.x) < 0.0)
	var drift := state.velocity * Vector3(0.7, 0, 0.7)
	var over := dir * Vector3(power, 0, power) + drift      # which way it goes over: a runner's own weight counts as much as the shot
	var way := atan2(over.dot(body.x), over.dot(body.z)) if over.length_squared() > 0.01 else chance % 628 * 0.01 - PI
	var limp := drift.length() < 2.4 and (zone == "head" or weapon_id == "molly" or weapon_id == "zone")
	var sprint := drift.dot(body.z) > 3.0 and chance % 5 < 2      # some tumble over, most just pitch forward
	var fall := _fall_for(way, [zone, "limp" if limp else "", "heavy" if power > 5.0 else "", "sprint" if sprint else ""], chance) if weapon_id != "bomb" else ""
	if fall != "":
		var f: Array = AvatarAnims.FALLS[fall.trim_suffix("~")]
		var side := -1.0 if fall.ends_with("~") else 1.0
		var turn := wrapf(way - float(f[4]) * side, -PI, PI) * 0.7 + float(f[9]) * side if f[4] != INF else 0.0
		if f[8] == "heavy":
			drift += dir * Vector3(power, 0, power)
		_ragdoll.follow(AvatarAnims.falls[fall], global_position, atan2(body.z.x, body.z.z), turn, Vector2(f[6], f[7]), f[5], drift, f[8] != "heavy" and f[8] != "sprint", f[8] == "heavy")
	else:
		if weapon_id == "bomb":
			_ragdoll.kick_all(dir * power * 0.5 + Vector3.UP * power * 0.45)
		# the body goes over, away from the shot, instead of sinking into a heap on the spot, and the knees give way
		over = Vector3(dir.x, 0.0, dir.z)
		if over.length_squared() < 0.01:
			over = body.z.rotated(Vector3.UP, chance % 100 * 0.012 - 0.6)
		_ragdoll.kick([P.HEAD, P.NECK, P.CHEST, P.SH_L, P.SH_R], over.normalized() * 1.2)
		_ragdoll.kick([P.KNEE_L, P.KNEE_R], body.z * 1.0 + body.x * (chance % 7 * 0.1 - 0.3))
	if is_instance_valid(_weapon) and not first_person:
		_arms.keep_hold()
		_lets_go = 0.0 if zone == "head" else 0.14 + 0.02 * (chance % 11)
	_pose._curl.fill(Vector2(0.45, 0.35))
	_pose.fingers()
	_pose.active = true

## Somebody's way to go down that fits a body going over `way` (radians from where it faces, + to its left).
func _fall_for(way: float, what: Array, chance: int) -> String:
	if not state.on_floor or state.sliding or state.mantling or state.wall_run != 0 or _crouch > 0.4:
		return ""
	var best := ""
	for special in [false, true]:
		var off := 1.05
		for id: String in AvatarAnims.FALLS:
			var f: Array = AvatarAnims.FALLS[id]
			if (f[8] != "") != special or (special and not f[8] in what):
				continue
			for name_: String in ([id, id + "~"] if chance % 2 == 0 else [id + "~", id]):
				var far := absf(wrapf(way - float(f[4]) * (-1.0 if name_.ends_with("~") else 1.0), -PI, PI)) if f[4] != INF else 0.0
				if far < off - 0.01:
					off = far
					best = name_
	return best

## The weapon leaves the hands and falls as its own thing.
func _drop_weapon(v: Vector3) -> void:
	_arms.held = false
	if not is_instance_valid(_weapon) or first_person:
		return
	if MatchManager.active and MatchManager.mode != "oitc" and state.weapon_id != "knife" and state.weapon_id != "butterfly":
		_weapon.visible = false
		return
	var xf := _weapon.global_transform
	_weapon.top_level = true
	_weapon.global_transform = xf
	var a := xf.origin
	var b: Vector3 = _arms.gun.muzzle.global_position if is_instance_valid(_arms.gun.muzzle) else a - xf.basis.z.normalized() * 0.4
	if a.distance_to(b) < 0.08:
		b = a - xf.basis.z.normalized() * 0.2
	_drop_len = a.distance_to(b)
	_drop_dir = (xf.basis.orthonormalized().inverse() * (b - a)).normalized()
	var spin := Vector3(randf_range(-0.8, 0.8), randf_range(-0.3, 0.6), randf_range(-0.8, 0.8))
	_drop = PackedVector3Array([a, b, a - (v - spin) / 90.0, b - (v + spin) / 90.0])
	_drop_ray.collision_mask = 1
	_drop_age = 0.0
	_drop_on = true

func _step_drop(delta: float) -> void:
	_drop_age += delta
	var space := get_world_3d().direct_space_state
	var moved := 0.0
	var down := false
	for i in 2:
		var p := _drop[i]
		var d := ((p - _drop[i + 2]) * 0.99 + Vector3(0, -14.0 * delta * delta, 0)).limit_length(0.25)
		_drop[i + 2] = p
		_drop[i] = p + d
	for _it in 3:
		var ab := _drop[1] - _drop[0]
		var corr := ab * (0.5 * (ab.length() - _drop_len) / maxf(ab.length(), 0.001))
		_drop[0] += corr
		_drop[1] -= corr
	for i in 2:
		_drop_ray.from = _drop[i + 2] + Vector3(0, 0.1, 0)
		_drop_ray.to = _drop[i] - Vector3(0, 0.035, 0)
		var hit := space.intersect_ray(_drop_ray)
		if not hit.is_empty():
			var out: Vector3 = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.035
			var vel := out - _drop[i + 2]
			vel -= (hit["normal"] as Vector3) * vel.dot(hit["normal"])
			_drop[i] = out
			_drop[i + 2] = out - vel * 0.5
			down = true
		moved = maxf(moved, _drop[i].distance_to(_drop[i + 2]))
	var f := (_drop[1] - _drop[0]).normalized()
	var basis := _weapon.global_basis.orthonormalized()
	basis = Basis(Quaternion(basis * _drop_dir, f)) * basis
	if down:
		# on the ground it rolls onto its side: its top turns to the horizon
		var side := f.cross(Vector3.UP)
		if side.length_squared() > 0.01:
			side = side.normalized() * (1.0 if side.dot(basis.y) >= 0.0 else -1.0)
			basis = Basis(Quaternion(basis.y, basis.y.slerp(side, minf(1.0, delta * 9.0)).normalized())) * basis
	_weapon.global_transform = Transform3D(basis.orthonormalized(), _drop[0])
	if _drop_age > 5.0 or (down and moved < 0.0006 and _drop_age > 0.5):
		_drop_on = false

func respawn() -> void:
	_dead = false
	_drop_on = false
	_arms.held = false
	for g in _arms.guns:
		if is_instance_valid(g.node):
			g.node.queue_free()
	_arms.guns = []
	_arms.gun = null
	_arms.old = null
	_weapon = null
	_hold_nade("")
	_ragdoll.active = false
	_pose.forget()
	_pivot.top_level = false
	_pivot.transform = Transform3D.IDENTITY
	_pose.active = true
	_skeleton.reset_bone_poses()
	_tree.active = true
	_state_name = ""
	_recoil = 0.0
	_recoil_v = 0.0
	_arms.shot = -1.0
	_arms.throw_at = -1.0
	_arms.stroke = -1.0
	_unhurt()
	_was_on_floor = true
	_fall_speed = 0.0
	_fresh = true
	set_hit_enabled(true)

func is_dead() -> bool:
	return _dead

func muzzle_transform() -> Transform3D:
	if _arms.gun != null and is_instance_valid(_arms.gun.muzzle):
		return _arms.gun.muzzle.global_transform.orthonormalized()
	var b := Basis(Vector3.UP, state.aim_yaw) * Basis(Vector3.RIGHT, state.aim_pitch)
	return Transform3D(b, global_position + Vector3(0, 1.45, 0) + b * Vector3(0.1, 0, -0.6))

## Watching through this body's eyes (spectating, killcam): its own body and weapon are not drawn, its shadow
## stays. Call with false when the camera leaves. A body made as first person is always like this.
func set_eyes_view(on: bool) -> void:
	if first_person or _mesh == null:
		return
	_eyes = on
	_mesh.visible = not on
	for g in _arms.guns:
		g.node.visible = not on or g.node.top_level

## Where this body's eyes are and where they look: -Z is the line of sight.
func eye_transform() -> Transform3D:
	var b := Basis(Vector3.UP, state.aim_yaw) * Basis(Vector3.RIGHT, state.aim_pitch)
	return Transform3D(b, head_position() + b * Vector3(0, 0.07, -0.09))

## Where a bone of the drawn body is (as AvatarPose counts them), on its feet or fallen.
func limb(bone: int) -> Transform3D:
	return _skeleton.global_transform * Transform3D(_pose.gb[bone], _pose.gp[bone])

# what the match knows by zone: [bone, the next one, how far about it a hit may be, how far past it a bolt goes; metres]
const PIERCED := {
	"head": [[AvatarPose.HEAD, AvatarPose.NECK, 0.06, 0.05]],
	"body": [[AvatarPose.HIPS, AvatarPose.CHEST, 0.09, 0.07], [AvatarPose.UPPER, AvatarPose.NECK, 0.09, 0.07]],
	"arm": [[AvatarPose.UA_L, AvatarPose.LA_L, 0.02, 0.09], [AvatarPose.LA_L, AvatarPose.HA_L, 0.02, 0.09], [AvatarPose.UA_R, AvatarPose.LA_R, 0.02, 0.09], [AvatarPose.LA_R, AvatarPose.HA_R, 0.02, 0.09]],
	"leg": [[AvatarPose.UL_L, AvatarPose.LL_L, 0.04, 0.10], [AvatarPose.LL_L, AvatarPose.FT_L, 0.03, 0.09], [AvatarPose.UL_R, AvatarPose.LL_R, 0.04, 0.10], [AvatarPose.LL_R, AvatarPose.FT_R, 0.03, 0.09]],
}
## What flew along `dir` and struck `zone` about `at` stays in this body: [the bone it is in, where its tip is]. The match
## judges a shot where the shooter saw the body: here it is put where the body is.
func pierced(at: Vector3, dir: Vector3, zone: String) -> Array:
	var out: Array = []
	var least := INF
	for b: Array in PIERCED.get(zone, PIERCED["body"]):
		var from := limb(b[0]).origin
		var to := limb(b[1]).origin
		if zone == "head":
			to = from + (from - to).normalized() * 0.16      # (the head is above its joint)
		var near := Geometry3D.get_closest_points_between_segments(from, to, at - dir, at + dir * 2.0)
		var far := near[0].distance_to(near[1])
		if far < least:
			least = far
			out = [b[0], near[0] + (near[1] - near[0]).limit_length(b[2]) + dir * float(b[3])]
	return out

func head_position() -> Vector3:
	if _skeleton == null:
		return global_position + Vector3(0, HEAD_HEIGHT, 0)
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("Head")).origin

# ------------------------------------------------------------------ thruster jets

func _build_jets() -> void:
	if _jet_mesh == null:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.07
		cone.bottom_radius = 0.008
		cone.height = 0.42
		cone.radial_segments = 10
		cone.rings = 1
		cone.cap_top = false
		cone.cap_bottom = false
		_jet_mesh = cone
		var noise := NoiseTexture2D.new()
		noise.width = 128
		noise.height = 128
		noise.seamless = true
		var fn := FastNoiseLite.new()
		fn.frequency = 0.03
		noise.noise = fn
		_jet_mat = ShaderMaterial.new()
		_jet_mat.shader = JET_SHADER
		_jet_mat.set_shader_parameter(&"noise_tex", noise)
	var att := BoneAttachment3D.new()
	att.name = "Jets"
	att.bone_name = "UpperChest"
	_skeleton.add_child(att)
	_jets = att
	var m := 1.0 / _unit
	for sx: float in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = _jet_mesh
		mi.material_override = _jet_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3.ONE * m
		# on the back, below the shoulder blades, pointing down and a little back
		mi.position = Vector3(sx * 0.11, -0.02, -0.16) * m + Vector3(0, -0.20, -0.05) * m
		mi.rotation = Vector3(-0.22, 0.0, sx * 0.10)
		att.add_child(mi)
	att.visible = false

# ------------------------------------------------------------------ hit shapes

func _build_hit_areas() -> void:
	for z: String in ZONES:
		var area := Area3D.new()
		area.name = "Hit_" + z
		area.collision_layer = 4
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("combatant_id", combatant_id)
		area.set_meta("hit_zone", z)
		add_child(area)
		_areas[z] = area
	var head := SphereShape3D.new()
	head.radius = 0.125
	_add_shape("head", head)
	var chest := BoxShape3D.new()
	chest.size = Vector3(0.40, 0.33, 0.25)
	_add_shape("chest", chest)
	var belly := BoxShape3D.new()
	belly.size = Vector3(0.34, 0.30, 0.22)
	_add_shape("stomach", belly)
	for l: Array in HIT_LIMBS:
		var cap := CapsuleShape3D.new()
		cap.radius = l[3]
		cap.height = 0.4
		_add_shape(l[0], cap)

func _add_shape(zone: String, shape: Shape3D) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	(_areas[zone] as Area3D).add_child(cs)
	_hit_shapes.append(cs)

func set_hit_enabled(on: bool) -> void:
	for z: String in _areas:
		(_areas[z] as Area3D).collision_layer = 4 if on else 0

func hit_areas() -> Array:
	return _areas.values()

func _bind_hits() -> void:
	_hit_pos.resize(HIT_BONES.size())
	_limb_a.resize(HIT_LIMBS.size())
	_limb_b.resize(HIT_LIMBS.size())
	for k in HIT_LIMBS.size():
		var l: Array = HIT_LIMBS[k]
		_limb_a[k] = HIT_BONES.find(l[1])
		_limb_b[k] = HIT_BONES.find(l[2])
		(_hit_shapes[3 + k].shape as CapsuleShape3D).height = AvatarAnims.ref_bones[_limb_b[k]].length() + float(l[4]) + 2.0 * float(l[3])

## Runs after the skeleton has its final pose: moves the hit shapes. They follow the reference body (Veto's
## proportions, see AvatarPose.rp), so every skin is hit in exactly the same places.
static var cost_usec: int = 0      # time spent in apply() and hit shapes, all bodies, since last read

func _after_pose() -> void:
	var t0 := Time.get_ticks_usec()
	if _pose.hold_pose and not _dead:
		return      # same pose as the frame before: nothing moved
	_move_hit_shapes()
	if not _arms.moves.out.is_empty():
		_drop_things()
	if _mesh != null and not (_dead and _ragdoll.asleep) and not MatchManager.dedicated:
		# the shader presses the pack flat against the back: it needs to know where the back is, alive or fallen
		var cg := _skeleton.get_bone_global_pose(_pose._b[&"UpperChest"]) if _dead else Transform3D(_pose.gb[AvatarPose.UPPER], _pose.gp[AvatarPose.UPPER])
		_mesh.set_instance_shader_parameter(&"chest_pos", cg.origin)
		_mesh.set_instance_shader_parameter(&"back_dir", -cg.basis.z.normalized())
	cost_usec += Time.get_ticks_usec() - t0

## What a shot or a reload lets fall: cases out of the port or the cylinder, an empty magazine.
func _drop_things() -> void:
	var fx := FXManager.instance
	var g := _arms.gun
	if fx != null and not first_person and is_visible_in_tree():
		var at := g.node.global_transform.orthonormalized()
		for e: Array in _arms.moves.out:
			match e[1]:
				"case":
					if is_instance_valid(g.eject):
						fx.spawn_casing(g.eject.global_position, at.basis.x, at.basis.y)
				"brass":
					for i in int(e[2]):
						fx.spawn_casing((g.parts["cylinder"][1] as Node3D).global_position, at.basis.z * 0.3, -at.basis.y * 0.3)
				"spill":      # (a pair of shells)
					for side: float in [-0.3, 0.3]:
						fx.spawn_casing((g.parts[e[2]][1] as Node3D).global_position, (at.basis.z + at.basis.x * side) * 0.4, at.basis.y)
				"vent":
					var from := (g.parts[e[2]][1] as Node3D).global_position
					fx.pools.burst(FXPools.HAZE, ceili(4.0 * float(e[3])), from, at.basis.y, 0.5, 0.4, 1.2, Color(0.8, 0.82, 0.85, 0.35), 0.05, 0.11)
					fx.pools.burst(FXPools.SPARK, ceili(5.0 * float(e[3])), from, at.basis.y, 0.8, 1.0, 3.0, Color(1.0, 0.6, 0.25, 1.0), 0.006, 0.011)
				"fall":
					var out := fx.drop_part(g.parts[e[2]][1], at.basis * (e[3] as Vector3) + state.velocity) as MeshInstance3D
					if out != null and g.lit.has(e[2]):      # a battery that is spent
						var dark := g.lit[e[2]][0].duplicate() as BaseMaterial3D
						dark.emission_energy_multiplier = 0.05
						out.set_surface_override_material(0, dark)
	_arms.moves.out.clear()

func _move_hit_shapes() -> void:
	if _dead or _hit_shapes.is_empty():
		return
	var to_local := global_transform.affine_inverse() * _skeleton.global_transform
	var rot := to_local.basis.orthonormalized()
	for i in HIT_BONES.size():
		_hit_pos[i] = to_local.origin + rot * _pose.rp[i]
	var chest := rot * _pose.gb[AvatarPose.UPPER]
	var belly := rot * _pose.gb[AvatarPose.SPINE]
	var neck := _hit_pos[4]
	var head := _hit_pos[5]
	_hit_shapes[0].position = head + (head - neck).normalized() * 0.085
	_hit_shapes[1].transform = Transform3D(chest, (_hit_pos[2] + neck) * 0.5 + chest.y * 0.02)
	_hit_shapes[2].transform = Transform3D(belly, (_hit_pos[0] + _hit_pos[2]) * 0.5 - belly.y * 0.02)
	for k in HIT_LIMBS.size():
		var a := _hit_pos[_limb_a[k]]
		var b := _hit_pos[_limb_b[k]]
		var axis := b - a
		if axis.length_squared() < 1e-6:
			continue
		axis = axis.normalized()
		b += axis * float(HIT_LIMBS[k][4])
		var x := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
		_hit_shapes[3 + k].transform = Transform3D(Basis(x, axis, x.cross(axis)), (a + b) * 0.5)
