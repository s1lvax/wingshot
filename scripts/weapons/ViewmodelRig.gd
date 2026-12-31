class_name ViewmodelRig
extends Node3D

# What the player holds and sees in first person: the weapon model, two gloved arms closed on it, and all of its
# motion. Lives under the viewmodel camera (own viewport, own field of view, layer 2), which this script keeps on
# top of the world camera so the weapon is lit by the world's own sun, sky and shadows.
#
# Motion is layered and springy: a base pose (hip, aim, sprint, slide, wall-run, air) plus bob, sway, breathing,
# recoil and the move being played. Every weapon has moves of its own, keyed by hand (ViewClip, sets/); the hands go
# between holds that were measured onto the weapon (Grip, assets/models/hands/holds.json). Any change of move blends.

const LAYER := 2
const BODY := preload("res://scripts/weapons/view/sets/Body.gd")
const SKY_SHARE := 0.45                             # how much of the sky what is in the hand mirrors: walls stand round it
const M := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)), Vector3.ZERO)
# hand space -> weapon space for a right hand on a pistol grip, and for a (mirrored) support hand under a fore-end
const BASE_GRIP := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
const BASE_UNDER := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))
# what the stride does to a throwable, and to a weapon whose set has no table of its own (see ViewClip.wave)
const WALK := {"x": [0.0099, 0.0, 0.0, 0.0], "y": [0.0, 0.0, -0.0057, 1.2], "p": [0.0, 0.0, 1.21, 1.6], "t": [0.88, 0.0, 0.0, 0.0], "r": [2.2, 0.0, 0.0, 0.0]}
const RUN := {"x": [0.0257, 0.0, 0.0, 0.0], "y": [0.0, 0.0, -0.0149, 1.2], "z": [0.0162, 1.57, 0.0, 0.0], "p": [0.0, 0.0, 3.24, 1.6], "t": [4.59, 0.0, 0.0, 0.0], "r": [5.13, 0.0, 0.0, 0.0]}
const ELBOW_R := Vector3(0.30, -0.46, 0.22)
const ELBOW_L := Vector3(0.30, -0.95, -0.32)      # in the mirrored space: the left elbow is at -x

var current_weapon_id: String = "shrike"
var melee_weapon_id: String = "knife"
var finish: String = ""
var operator_team: String = "attack"
var debug_freeze := false                         # screenshots: stop idle motion

var _pivot: Node3D
var _model: Node3D
var _right: HandRig
var _left: HandRig
var _fx: ViewFx
var _scope: ScopeOverlay
var _knife: KnifeMoves
var _karambit: KnifeMoves
var _butterfly: ButterflyMoves
var _mounted_parts: Array = []
var _sight: OpenSight                              # the light in an open sight, null for the others
var fill: OmniLight3D
var _view: Dictionary = {}
var _spec: Dictionary:                             # the weapon in hand, as the class of whoever holds it makes it
	get: return MatchManager.spec_of(MatchManager.watched_id if MatchManager.watched_id != "" else MatchManager.local_id, current_weapon_id)
var _kind := "pistol"
var _mesh: TriangleMesh
var _poses: Dictionary = {}
var _parts: Dictionary = {}
var _rest: Dictionary = {}
var _rest_in: Dictionary = {}                       # the same in the weapon's space
var _anchor: Dictionary = {}
var _props: Dictionary = {}                         # what the hands bring to it (a set's PROPS): parts too, out of sight at rest
var _model_cache: Dictionary = {}
var _pose_cache: Dictionary = {}

# springs
var _s_recoil_pos := Spring3.new(5.5, 0.55)
var _s_recoil_rot := Spring3.new(5.0, 0.5)
var _s_sway := Spring3.new(4.2, 0.62)
var _s_bob_pos := Spring3.new(7.0, 0.8)
var _s_bob_rot := Spring3.new(7.0, 0.8)
var _s_air := Spring3.new(3.4, 0.45)
var _s_base_pos := Spring3.new(5.2, 0.82)
var _s_base_rot := Spring3.new(5.2, 0.82)
var _s_lean := Spring3.new(2.7, 0.62)               # where the feet go, as the arms take it up: side, low, ahead (BODY.LEAN)
var _s_drift := Spring3.new(1.9, 0.55)              # which way the body flies, as the arms take it up: right, ahead (BODY.DRIFT)
var _s_act_pos := Spring3.new(9.0, 0.75)
var _s_act_rot := Spring3.new(9.0, 0.75)
var _s_cam := Spring3.new(6.5, 0.6)                 # a knock to the eye itself (degrees), on top of the game's camera

var _time := 0.0
var _bob_phase := 0.0
var _ads := 0.0
var _heat := 0.0            # the kills a Reactive Core shows
var _mouse := Vector2.ZERO
var _last_cam_y := 0.0
var _vy := 0.0
var _was_grounded := true
var _air_time := 0.0

# the running action
var _act := ""
var _act_t := 0.0
var _act_prev := 0.0
var _act_dur := 0.0
var mantling := false                               # GAME hook, set every frame: going over a ledge
var _was_mantling := false
var _was_boosting := false
var _stance := ""                                   # what the body is doing (sets/Body.gd): "" on its feet, air, slide, wall_l, wall_r
var _leapt := false
var _running := false
var _jolts: Array = []                              # what has just happened to it: [curves, seconds since, how hard, which side]
var _rumble := 0.0
var _burn := 0.0                                    # how far the thrusters carry the weapon: 1 while they burn
var _off := "l_support"                             # where the free hand is while nothing else is asked of it
var _off_w := 0.0
var _work: BombWork
var _carry := Transform3D.IDENTITY                  # what walking, turning, jumping and landing do to a held throwable (camera space)
var _nade: Node3D                                   # the throwable in the left hand, until it leaves
# the weapon's own moves (see ViewClip)
const MIX := 0.12                                   # a new move takes over from whatever was on screen in this long
const OPEN_HAND: Array = [-10, 6, 8, 8, 18, 10, 8, 22, 12, 12, 26, 14, 16, 30, 16, 42, 4, 0, 3, 8]      # on its way to something
var _stem := ""                                     # the model on screen, by its file: holds and moves go by it
var _tune: Dictionary = {}                          # every table of its set
var _clip: Dictionary = {}                          # the move being played, {} for the rig's own (throw, bomb)
var _rate := 1.0                                    # how much faster than written
var _stay: Dictionary = {}                          # parts the last round left standing open
var _seen := {"push": [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], "parts": {}, "spin": Transform3D.IDENTITY, "L": [], "R": []}      # what is on screen now
var _mix: Dictionary = {}                           # what was on screen when the move changed
var _mix_t := 0.0
var _mix_len := MIX
var _swap_t := -1.0                                 # >= 0: the weapon on screen is going down, the next one follows
var _still := 0.0                                   # seconds until the hands fidget
var _host_phase := 0.0
var _last_shot := -9.0                              # by _time
var debug_rounds := -1                              # tests and strips: what the magazine holds
var charge := 0.0                                   # GAME hook, set every frame: how far a held trigger has charged the weapon, 0..1
var _coil := 0.0                                    # the same as the weapon shows it: let go, it falls back in a moment
var thermal_charge := 0.0                           # GAME hook, set every frame: how far a thermal scope has warmed up, 0..1
var _hood := Spring3.new()                          # its housing (a set's THERMAL), in x: 0 it stands open, 1 it is shut over the optic
var _lamp: StandardMaterial3D                       # and what its lights give more than they are painted
var _lit: Dictionary[String, BaseMaterial3D] = {}   # parts that glow by themselves (a set's GLOW): part -> its own material
var _spent: BaseMaterial3D                          # of the one that fell out last: it must not go before the thing itself
var _ads_prev := 0.0
var _aim_way := 0.0                                 # 1 the sights are coming up, 0 going down (held between two ticks of the aim clock)
var _aim_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # how far it was from where it is carried when the aim began to move
var _aim_since := 9.0                               # seconds since then
var _aim_in := 0.0                                  # the same, eased
var _give := 1.0                                    # how free the weapon is to do what a move asks of it: 0 = held still at the eye
var game_sprinting: int = -1                        # GAME hook, set every frame: 1 sprinting, 0 not, -1 not told
var game_vel := Vector3.ZERO                        # GAME hook, set every frame: how the body moves as it looks (right, up, back), m/s
var game_crouching := false                         # GAME hook, set every frame
var _host: Node                                     # the player controller above us (speed_fx)
var _sprint := 0.0                                  # 0 hip, 1 fully into the sprint carry
var _pace := 0.0                                    # how far the stride swings it: how fast the feet go, times _stir
var _grit := 0.0                                    # how hard the ground of a slide is felt
var _fall := 0.0                                    # the fastest it has come down since the feet left the ground, m/s
var _hand_l := {"a": "l_support", "b": "l_support", "w": 0.0}
var _hand_r := {"a": "r_grip", "b": "r_grip", "w": 0.0}
var _snd: Array[AudioStreamPlayer] = []
var _snd_end: Array[float] = []                     # when each of them is cut off, by _time
var _snd_i := 0
var _world_cam: Camera3D
var _vm_cam: Camera3D

func _ready() -> void:
	MatchManager.shot_fired.connect(_on_shot_fired)
	get_tree().node_added.connect(_on_node_added)
	for type: String in ["Light3D", "Hud"]:
		for n in get_tree().root.find_children("*", type, true, false):
			_on_node_added(n)
	_pivot = Node3D.new()
	_pivot.name = "WeaponPivot"
	add_child(_pivot)
	_right = HandRig.new(false)
	_right.name = "RightArm"
	_pivot.add_child(_right)
	_left = HandRig.new(true)
	_left.name = "LeftArm"
	_pivot.add_child(_left)
	_right.set_layers(LAYER)
	_left.set_layers(LAYER)
	_fx = ViewFx.new()
	_pivot.add_child(_fx)
	_karambit = KnifeMoves.new()
	_butterfly = ButterflyMoves.new()
	_knife = _karambit
	MatchManager.state_changed.connect(_sync_attachments)
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_snd.append(p)
		_snd_end.append(-1.0)
	_vm_cam = get_parent() as Camera3D
	# a low fill from over the left shoulder: in deep shade the weapon still reads, in sun it does nothing
	fill = OmniLight3D.new()
	fill.position = Vector3(-0.35, 0.35, 0.30)
	fill.omni_range = 2.5
	fill.omni_attenuation = 0.6
	fill.light_energy = 0.55
	fill.light_color = Color(0.86, 0.90, 1.0)
	fill.light_specular = 0.6
	fill.light_cull_mask = LAYER
	fill.layers = LAYER
	add_child(fill)
	_take_over_lighting()
	_scope = ScopeOverlay.new()
	add_child(_scope)
	set_operator(operator_team)
	equip_weapon("shrike")

# ---- the lens: the viewmodel camera rides on the world camera, so the world's light falls on the weapon ----------

func _take_over_lighting() -> void:
	if _vm_cam == null:
		return
	for c in _vm_cam.get_parent().get_children():
		if c is DirectionalLight3D:
			(c as DirectionalLight3D).visible = false    # the fixed stand-in lights: the world's sun does this now
	_vm_cam.near = 0.012
	_vm_cam.far = 6.0

func _on_node_added(n: Node) -> void:
	if n is Light3D:
		# a light is only seen by a camera that sees its layer: let the world's lights reach the weapon's lens too
		(n as Light3D).layers |= LAYER
	elif n is Hud:
		(n as Hud).external_scope = true                     # the scope picture is drawn here, not by the HUD

func _sync_camera() -> void:
	if _vm_cam == null:
		return
	if _world_cam == null or not is_instance_valid(_world_cam) or not _world_cam.current:
		_world_cam = null
		var vp := _vm_cam.get_viewport()
		var host := vp.get_parent().get_viewport() if vp != null and vp.get_parent() != null else null
		if host != null:
			_world_cam = host.get_camera_3d()
	if _vm_cam.environment != null and _vm_cam.environment.background_energy_multiplier != SKY_SHARE:
		_vm_cam.environment.background_energy_multiplier = SKY_SHARE
	if _world_cam != null and _world_cam != _vm_cam:
		_vm_cam.global_transform = _world_cam.global_transform
		if _vm_cam.environment == null and _world_cam.get_world_3d() != null and _world_cam.get_world_3d().environment != null:
			_vm_cam.environment = ViewFx.lens_environment(_world_cam.get_world_3d().environment)

# Whose arms these are: the side decides the stripe on the sleeve, the operator the dyes
func set_operator(team: String, skin: String = "") -> void:
	operator_team = team
	var suit := ViewFx.suit_material(skin, team)
	for arm: HandRig in [_right, _left]:
		arm.set_material(suit)

# ---- equipping ---------------------------------------------------------------------------------------------------

# Every weapon loaded and its hands solved while the match loads: 30 to 60 ms each, a stall if left to the first draw.
# `spread`: one a frame, so that the loading picture keeps moving
func warm_up(spread: bool = false) -> void:
	for type: String in UtilityTunables.HOLD:
		_ready_nade(type)
	if _vm_cam != null:                                     # what they show is drawn once, too small to see: the hands' own lens needs other shaders than the world's
		var speck := Node3D.new()
		speck.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0.0, 0.0, -0.5))
		for type: String in _nade_scene:
			speck.add_child(_make_nade(type))
		_fx.warm_up(speck)
		BombWork.warm_up(speck)
		_vm_cam.add_child(speck)
		get_tree().process_frame.connect(speck.queue_free, CONNECT_ONE_SHOT)
	var was := current_weapon_id
	for id: String in WeaponDB.WEAPONS:
		if not _pose_cache.has(WeaponDB.get_model_path(id, finish)):
			equip_weapon(id, true)
			if _kind == "knife":
				_knife._build(self)
			if spread:
				await get_tree().process_frame
	if current_weapon_id != was:
		equip_weapon(was, true)

# The match's weapon changes at once; on screen the old one goes down first, in the way of its own, and the time that
# takes comes off the new one's draw. `quiet`: simply there.
func equip_weapon(weapon_id: String, quiet: bool = false) -> void:
	var same := weapon_id == current_weapon_id
	current_weapon_id = weapon_id
	if not quiet and not same and _swap_t < 0.0 and _act != "throw" and _act != "bomb" and is_instance_valid(_model) and _model.visible:
		_swap_t = _put_away()
		if _swap_t >= 0.0:
			return
	_swap_t = -1.0
	_swap()
	if not quiet:
		_take_out(float(_spec["draw_block"]))

# how long the weapon on screen takes to go; -1: it is just gone
func _put_away() -> float:
	if _kind == "knife":
		_knife.start(self, "away")
		return float(KnifeMoves.CLIPS["away"]["dur"])
	if ViewClip.of(_stem, "away").is_empty():
		return -1.0
	_start_action("away", 0.0)
	return _act_dur

# something the match wants done now: a weapon still on its way is there
func _ready_now() -> void:
	if _swap_t >= 0.0:
		_swap_t = -1.0
		_swap()

# the model on screen becomes the match's weapon
func _swap() -> void:
	var weapon_id := current_weapon_id
	_view = WeaponDB.get_view(weapon_id)
	_kind = WeaponView.kind_of(weapon_id)
	_knife = _butterfly if weapon_id == "butterfly" else _karambit
	_stop_action()
	_coil = 0.0
	if is_instance_valid(_model):
		_pivot.remove_child(_model)
		_model.queue_free()
		_model = null
	var path := WeaponDB.get_model_path(weapon_id, finish)
	_stem = ViewClip.stem(path)
	_tune = ViewClip.tune(_stem)
	_model = WeaponView.load_view(weapon_id, path, _model_cache)
	_pivot.add_child(_model)
	_pivot.move_child(_model, 0)
	(_model.get_child(0) as Node3D).scale *= float(_view.get("size", 1.0))
	var key := path
	if not _pose_cache.has(key):
		_mesh = WeaponView.collision_mesh(_model)
	_props = _tune.get("PROPS", {})
	for p: String in _props:
		var file := "res://assets/models/weapons/%s.glb" % _props[p]["file"]
		if not _model_cache.has(file):
			_model_cache[file] = load(file)
		var prop := (_model_cache[file] as PackedScene).instantiate() as Node3D
		prop.name = "part_" + p
		prop.transform = Transform3D(_euler(_props[p].get("rot", Vector3.ZERO)), _props[p]["at"])
		_model.get_child(0).add_child(prop)
	_sight = OpenSight.of(_stem)
	if _sight != null:
		_model.add_child(_sight)
	_set_layer(_model)
	_bind()
	SkinCatalog.apply_skin(_model, finish if finish != "" else WeaponDB.local_finish(weapon_id))
	_mounted_parts = []
	_sync_attachments()
	_stay = ViewClip.of(_stem, "shot", true).get("stay", {}) if _rounds() == 0 else {}
	_reset_parts()
	if not _pose_cache.has(key):
		_build_poses()
		_pose_cache[key] = [_poses, _mesh]
	_poses = _pose_cache[key][0]
	_mesh = _pose_cache[key][1]                              # the knife closes its fingers on this again at every draw
	_fx.attach(_anchor["muzzle"])
	if _vm_cam != null:
		_vm_cam.fov = float(_view.get("fov", 68.0))
	_hand(true, "l_support", "l_support", 0.0)
	_hand(false, "r_grip", "r_grip", 0.0)
	_left.visible = _view.get("two_handed", true)
	_mix_t = 0.0
	_still = 6.0                                             # (a weapon just come into view is not played with yet)

# the weapon comes up from below with its own draw: after a switch, and when a throwable is put away
func _take_out(seconds: float) -> void:
	_play(_view.get("draw_sound", "swap_rifle"), -6.0)
	if _kind == "knife":
		_s_base_pos.snap(_view["hip"] + Vector3(0.05, -0.32, 0.08))
		_s_base_rot.snap(Vector3(-0.9, 0.5, 0.3))
		_knife.start(self, "draw")
		return
	# each weapon comes out its own way; firing, reloading or anything else cuts it at once
	_start_action("draw", seconds)
	_mix_t = 0.0
	_s_base_pos.snap(_view["hip"])
	_s_base_rot.snap(_view["hip_rot"])

# What the magazine of whoever is on screen holds; 99 when there is no match to ask
func _sync_attachments() -> void:
	if not is_instance_valid(_model):
		return
	var on: Dictionary = _spec.get("attachments", {})
	var want: Array = []
	for k: String in ["mag", "laser"]:
		var v := str(on.get(k, ""))
		if v != "":
			want.append(v)
	if want == _mounted_parts:
		return
	_mounted_parts = want
	AttachVisuals.mount(self, want)

func _rounds() -> int:
	if debug_rounds >= 0:
		return debug_rounds
	var c: Dictionary = MatchManager.shown(MatchManager.watched_id if MatchManager.watched_id != "" else MatchManager.local_id)
	return int(c.get("ammo", 99))

func _set_layer(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = LAYER
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).extra_cull_margin = 1.0
	for ch in node.get_children():
		_set_layer(ch)

func _bind() -> void:
	_parts.clear()
	_rest.clear()
	_rest_in.clear()
	_anchor.clear()
	for a: String in WeaponView.ANCHORS:
		_anchor[a] = WeaponView.anchor(_model, a)
	for n: Node3D in _model.find_children("part_*", "Node3D", true, false):
		var p := str(n.name).trim_prefix("part_")
		_parts[p] = n
		_rest[p] = n.transform
		_rest_in[p] = WeaponView.local_xform(_model, n)
	_lit.clear()
	_fx.warm(Vector3.ZERO, 0.0)
	for p: String in _tune.get("GLOW", []):
		_own_glow(p)
	if _tune.has("THERMAL"):                                 # (the file has it shut)
		var hood := _parts["thermal"] as MeshInstance3D
		_rest["thermal"] = hood.transform * Transform3D(_euler(Vector3(_tune["THERMAL"]["open"], 0, 0)), Vector3.ZERO)
		_hood = Spring3.new(_tune["THERMAL"]["spring"][0], _tune["THERMAL"]["spring"][1])
		_lamp = StandardMaterial3D.new()                     # its lights once more, over whatever skin it wears
		_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lamp.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_lamp.albedo_texture = (hood.mesh.surface_get_material(0) as BaseMaterial3D).emission_texture
		hood.material_overlay = _lamp

# A part's material is its own from now on (the weapon has one for all of it): what hangs on to the old one keeps its light
func _own_glow(p: String) -> void:
	var skin := _parts.get(p) as MeshInstance3D
	var m := skin.get_active_material(0) as BaseMaterial3D if skin != null else null
	if m != null:
		_lit[p] = m.duplicate()
		skin.set_surface_override_material(0, _lit[p])

func _apos(a: String) -> Vector3:
	return WeaponView.local_xform(_model, _anchor[a]).origin

# ---- hand poses, solved once per model ---------------------------------------------------------------------------

func _build_poses() -> void:
	_poses = {}
	var open_hand := HandRig.curl_deg([8, 10, 12, 22, 28, 16, 26, 32, 18, 30, 36, 20, 34, 40, 22])
	var fist := HandRig.curl_deg([30, 35, 40, 70, 80, 50, 75, 85, 55, 78, 88, 55, 80, 90, 55])
	# hands that have left the weapon (camera space, resolved every frame)
	_poses["l_away"] = {"xf": Transform3D(Basis(Vector3.UP, deg_to_rad(-30.0)) * BASE_UNDER, Vector3(0.20, -0.52, -0.12)), "curl": open_hand, "cam": true}
	# turned in across the body, so the eye sees the fingers come round and not the open heel of the fist
	_poses["r_show"] = {"xf": Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-12.0)) * Basis(Vector3.UP, deg_to_rad(58.0)) * BASE_GRIP, Vector3(0.20, -0.17, -0.40)), "curl": fist, "cam": true}
	for n: String in _poses:
		if _poses[n].get("cam", false):
			var xf: Transform3D = _poses[n]["xf"]
			xf.origin.z *= _lens()
			_poses[n]["xf"] = xf
	for n: String in BODY.POSES:
		_poses[n] = Grip.make(_left if n.begins_with("l_") else _right, null, BODY.POSES[n])
	for n: String in UtilityTunables.LEFT:                     # the free hand at a throwable: in its space, or in that of the lighter beside it
		var fit: Array = UtilityTunables.LEFT[n]
		_poses[n] = {"xf": fit[0], "curl": HandRig.curl_deg(fit[1]), "nade": UtilityTunables.LIGHTER_AT if n in ["l_flint", "l_lit"] else Transform3D.IDENTITY}
	for type: String in UtilityTunables.PIN_AT:                # on the pin's ring as it takes up the slack, and with the pin out
		var pin := Transform3D(Basis.IDENTITY, UtilityTunables.PIN_AT[type])
		for to: Array in [["l_tug_", UtilityTunables.TUG, Vector3.ZERO], ["l_strain_"] + (UtilityTunables.STRAIN[type] as Array), ["l_pull_", UtilityTunables.PULL, UtilityTunables.PULL_TURN]]:
			var p: Dictionary = (_poses["l_ring_" + type] as Dictionary).duplicate()
			p["xf"] = M * pin * Transform3D(_euler(to[2]), to[1]) * pin.affine_inverse() * M * (p["xf"] as Transform3D)
			_poses[to[0] + type] = p
	var cocked: Dictionary = (_poses["l_flint"] as Dictionary).duplicate()      # the lighter on its way up, the thumb over its wheel
	cocked["xf"] = M * Transform3D(_euler(UtilityTunables.FLICK[1]), UtilityTunables.FLICK[0]) * M * (cocked["xf"] as Transform3D)
	cocked["curl"] = (cocked["curl"] as PackedFloat32Array).duplicate()
	for joint: int in UtilityTunables.FLICK_THUMB:
		cocked["curl"][joint] = deg_to_rad(UtilityTunables.FLICK_THUMB[joint])
	_poses["l_wheel"] = cocked
	var hold := Grip.holds(_stem)
	if hold.is_empty():                                       # the knife: KnifeMoves has the hands, but for a throw
		var g := _apos("grip")
		var gb := Basis(Vector3.UP, deg_to_rad(-14.0)) * Basis(Vector3.RIGHT, deg_to_rad(-20.0)) * BASE_GRIP
		_poses["r_grip"] = {"xf": Transform3D(gb, g + Vector3(0.015, 0.0, 0.0) - gb * HandRig.PALM), "curl": fist}
		_poses["l_support"] = _poses["l_away"]
	for book: Dictionary in [hold, _tune.get("POSES", {})]:
		for n: String in book:
			var how: Dictionary = book[n]
			if not how.has("like"):
				_poses[n] = Grip.make(_left if n.begins_with("l_") else _right, _mesh, how)
				continue
			var p: Dictionary = (_poses[how["like"]] as Dictionary).duplicate()
			var c: PackedFloat32Array = (p["curl"] as PackedFloat32Array).duplicate()
			for f: String in how.get("fingers", {}):
				for k in 3:
					c[HandRig.FINGERS.find(f) * 3 + k] = deg_to_rad(how["fingers"][f][k])
			p["curl"] = c
			var xf: Transform3D = p["xf"]
			xf.origin += (how.get("by", Vector3.ZERO) as Vector3) * (Vector3(-1, 1, 1) if n.begins_with("l_") else Vector3.ONE)
			p["xf"] = xf
			_poses[n] = p

# What is off the weapon was placed behind a 68 degree lens: through a longer one it sits this much further away
func _lens() -> float:
	return tan(deg_to_rad(34.0)) / tan(deg_to_rad(float(_view.get("fov", 68.0)) * 0.5))

# Where a hand is in a pose, in the weapon's space (the left one's mirrored)
func _resolve(name: String, left: bool) -> Transform3D:
	var p: Dictionary = _poses.get(name, _poses["l_support" if left else "r_grip"])
	var xf: Transform3D = p["xf"]
	if p.has("nade"):
		return M * _nade.transform * (p["nade"] as Transform3D) * M * xf if is_instance_valid(_nade) else _resolve("l_away", left)
	if p.get("cam", false):
		var inv := _pivot.transform.affine_inverse()
		if p.has("swing"):                                    # an arm that runs along with the legs
			var s := _pumped(p["swing"])
			var turn := _euler(s[1])
			xf.basis = (M.basis * turn * M.basis if left else turn) * xf.basis
			xf.origin += (s[0] as Vector3) * (Vector3(-1, 1, 1) if left else Vector3.ONE)
		if _act == "throw" and not left:
			xf = _carry * xf
		if p.has("held") and _work != null:
			xf = (M * _work.moved * M if left else _work.moved) * xf
			if name == "r_key":
				xf.origin += _work.moved.basis * _work.finger(_act_t)
		return (M * inv * M * xf) if left else (inv * xf)
	if p.has("on") and _parts.has(p["on"]):
		# it holds a moving part: along with it goes the hand, turning only as far as a wrist would
		var d := WeaponView.local_xform(_model, _parts[p["on"]]) * (_rest_in[p["on"]] as Transform3D).affine_inverse()
		if p.has("turn"):
			var q := Basis(Quaternion.IDENTITY.slerp(d.basis.get_rotation_quaternion(), float(p["turn"])))
			var c: Vector3 = p.get("about", p["at"])
			d = Transform3D(q, d * c - q * c)
		return (M * d * M if left else d) * xf
	return xf

static func _euler(deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)), EULER_ORDER_YXZ)

func _curl(name: String, left: bool) -> PackedFloat32Array:
	var p: Dictionary = _poses.get(name, _poses["l_support" if left else "r_grip"])
	return p["curl"]

func _elbow(name: String, left: bool, rest: Vector3) -> Vector3:
	var p: Dictionary = _poses.get(name, _poses["l_support" if left else "r_grip"])
	var at: Vector3 = p.get("elbow", rest)
	return at + (_pumped(p["swing"])[0] as Vector3) * 0.6 if p.has("swing") else at

# How an arm that runs along with the legs is swung just now: it grows and dies away with the stride, as the weapon does
func _pumped(swing: Dictionary) -> Array:
	var s := ViewClip.wave(swing, _bob_phase)
	var much := minf(_pace, _stir())
	return [(s[0] as Vector3) * much, (s[1] as Vector3) * much]

# How much of the feet is in the hands. "Reduce motion" is for the eye, which has none of it (nor of breath, knocks and
# shaking); the weapon is still carried by somebody who walks, only more quietly.
func _stir() -> float:
	return 0.0 if debug_freeze else (0.65 if GameConfig.reduce_motion else 1.0)

func _apply_hands() -> void:
	if _knife.owns_hands:
		return
	var back := smoothstep(0.0, 1.0, _mix_t / _mix_len)
	for left: bool in [false, true]:
		var st: Dictionary = _hand_l if left else _hand_r
		var w: float = st["w"]
		var xf := _resolve(st["a"], left)
		var c := _curl(st["a"], left)
		var rest: Vector3 = ELBOW_L * Vector3(-1, 1, 1) if left else ELBOW_R
		var elbow := _elbow(st["a"], left, rest)
		if w > 0.0:
			xf = xf.interpolate_with(_resolve(st["b"], left), w)
			elbow = elbow.lerp(_elbow(st["b"], left, rest), w)
			# the fingers let go first and take hold last
			var u: float = st.get("u", w)
			c = HandRig.blend_curl(c, _curl(st["b"], left), smoothstep(0.30, 1.0, u))
			var spread: float = float(st.get("open", 0.0)) * smoothstep(0.0, 0.28, u) * (1.0 - smoothstep(0.62, 1.0, u))
			if spread > 0.0:
				c = HandRig.blend_curl(c, HandRig.curl_deg(OPEN_HAND), spread)
			var via: Vector3 = st.get("via", Vector3.ZERO)
			if via != Vector3.ZERO:
				via = _pivot.transform.basis.inverse() * via * (4.0 * w * (1.0 - w))
				xf.origin += via * (Vector3(-1, 1, 1) if left else Vector3.ONE)
		var pull := 0.0
		if not left and _clip.has("finger"):
			pull = ViewClip.ev(_clip["finger"], _act_t)
		elif not left and _coil > 0.0 and _tune.has("CHARGE"):
			pull = ViewClip.ev(_tune["CHARGE"]["finger"], _coil)
		if pull > 0.0:
			c = c.duplicate()                                # or the pose itself would be bent further with every frame
			c[3] += deg_to_rad(7.0) * pull
			c[4] += deg_to_rad(15.0) * pull
		var side := "L" if left else "R"
		if back > 0.0 and not (_mix[side] as Array).is_empty():
			xf = xf.interpolate_with(_mix[side][0], back)
			c = HandRig.blend_curl(c, _mix[side][1], back)
			elbow = elbow.lerp(_mix[side][2], back)
		_seen[side] = [xf, c, elbow]
		(_left if left else _right).apply(xf, c, _pivot.transform.affine_inverse() * elbow)
		if not left and is_instance_valid(_nade):
			_nade.transform = xf * _nade_in_hand
	if is_instance_valid(_nade):
		_take_along()
	if _work != null:
		_work.follow(self, _clip, _act_t)

func _hand(left: bool, a: String, b: String, w: float) -> void:
	var st := {"a": a, "b": b, "w": smoothstep(0.0, 1.0, clampf(w, 0.0, 1.0))}
	if left:
		_hand_l = st
	else:
		_hand_r = st

# where a hand is on its way through the keys of a move
func _track(left: bool, keys: Array, t: float) -> void:
	var i := keys.size() - 1
	while i > 0 and t < float(keys[i][0]):
		i -= 1
	if i == keys.size() - 1:
		_hand(left, keys[i][1], keys[i][1], 0.0)
		return
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var how: Dictionary = b[2] if b.size() > 2 else {}
	var u := clampf((t - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0])), 0.0, 1.0)
	var w := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
	match how.get("ease", ""):
		"hit": w = pow(u, 2.4)
		"go": w = 1.0 - pow(1.0 - u, 2.4)
	var st := {"a": a[1], "b": b[1], "w": w, "u": u, "via": how.get("via", Vector3.ZERO), "open": how.get("open", 0.6 if a[1] != b[1] else 0.0)}
	if left:
		_hand_l = st
	else:
		_hand_r = st

# ---- what the game calls -----------------------------------------------------------------------------------------

# `charged`: 0 for a plain shot, else how much of a full charge went out with it (WeaponDB.shot_spec)
func trigger_shot(charged: float = 0.0) -> void:
	_ready_now()
	if _kind == "knife":
		if _act == "throw":
			_stop_action()
		_knife.start(self, "light")
		return
	var rail := charged > 0.0 and _tune.has("RECOIL_RAIL")
	var spec := WeaponDB.shot_spec(current_weapon_id, charged)
	var dry := _rounds() == 0
	_recoil(_tune["RECOIL_RAIL" if rail else "RECOIL"])
	# two barrels side by side: the right one first, the left one last
	_fx.flash(float(_view.get("flash", 1.0)) * (2.0 if rail else 1.0), float(_view.get("bores", 0.0)) * (-1.0 if dry else 1.0), float(_view.get("lit", 1.0)), float(_view.get("ahead", -0.02)))
	if _scope != null:
		_scope.kick(float(spec["recoil_pitch"]) * float(_spec.get("recoil_mult", 1.0)))
	# GAME takes the next shot this much before the cycle is over: everything is home by then
	var cycle := float(spec["cycle_time"]) - WeaponDB.FIRE_GRACE_SEC
	# one right after the other, from the hip: some weapons have a quicker way for that
	var quick := _time - _last_shot < cycle + 0.30 and _ads < 0.3 and not dry and not ViewClip.of(_stem, "shot_quick").is_empty()
	_last_shot = _time
	_stay = {}
	_start_action("shot", cycle, dry, "shot_rail" if rail else "shot_quick" if quick else "")

# The blow of a shot, as far as it throws this weapon (centimetres and degrees), never twice quite the same.
# rand: how much of it is chance, sideways (cm), yaw and roll (deg); eye: the head's share; aimed: how much a firm aim takes off
func _recoil(rc: Dictionary) -> void:
	_s_recoil_pos.freq = rc["freq"][0]
	_s_recoil_rot.freq = rc["freq"][1]
	_s_recoil_pos.damp = rc["damp"][0]
	_s_recoil_rot.damp = rc["damp"][1]
	var s := (1.0 - _ads * float(rc.get("aimed", 0.5))) * float(_spec.get("recoil_mult", 1.0))
	var r: Vector3 = rc["rand"]
	_s_recoil_pos.punch(((rc["pos"] as Vector3) + Vector3(randf_range(-r.x, r.x), 0, 0)) * s)
	_s_recoil_rot.punch(((rc["rot"] as Vector3) + Vector3(0, randf_range(-r.y, r.y), randf_range(-r.z, r.z))) * s)
	_s_cam.punch((rc["eye"] as Vector3) * Vector3(1, 1 if randf() < 0.5 else -1, 1 if randf() < 0.5 else -1))

# 0 at sprint speed, 1 at the speed cap (the player controller's own number); 0 under "reduce motion"
func _speed_fx() -> float:
	if GameConfig.reduce_motion:
		return 0.0
	if _host == null or not is_instance_valid(_host):
		_host = get_parent()
		while _host != null and not ("speed_fx" in _host):
			_host = _host.get_parent()
	return float(_host.get("speed_fx")) if _host != null else 0.0

func _own_cam() -> Camera3D:
	var n: Node = get_parent()
	while n != null and not (n is PlayerController):
		n = n.get_parent()
	return (n as PlayerController).camera if n != null else null

# The Tormenta's shot leaves a line of vapour in the air: a thin white core that swells and thins out.
# a soft tube: thinner at the rim, fading in off the muzzle and out down range
const VAPOUR_CODE := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float a = 0.2;
uniform float len = 50.0;
uniform vec3 tint = vec3(0.86, 0.91, 1.0);
varying float h;
void vertex() { h = VERTEX.y / len + 0.5; }
void fragment() {
	float rim = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = tint;
	ALPHA = a * (0.4 + 0.6 * rim) * smoothstep(0.0, 0.06, h) * smoothstep(1.0, 0.45, h);
}"""
static var _vapour_shader: Shader

# Whose Tormenta leaves its trail from this view's muzzle: the player's own, or that of whoever is being watched, in the
# killcam's recorded shots too.
func _draws_vapour(shooter_id: String, weapon_id: String, info: Dictionary) -> bool:
	var watched := MatchManager.watched_id
	if weapon_id != "harrier" or shooter_id != (watched if watched != "" else MatchManager.local_id):
		return false
	return watched != "" or not info.get("replay", false)

func _on_shot_fired(shooter_id: String, weapon_id: String, _from: Vector3, to: Vector3, info: Dictionary) -> void:
	if not _draws_vapour(shooter_id, weapon_id, info) or _world_cam == null or not is_instance_valid(_world_cam):
		return
	var from := get_muzzle_offset_world(_world_cam)
	var dir := (to - from).normalized()
	from += dir * 1.2
	var length := minf(from.distance_to(to), 160.0)
	if length < 2.0:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.012
	mesh.bottom_radius = 0.02
	mesh.height = length
	mesh.radial_segments = 8
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	if _vapour_shader == null:
		_vapour_shader = Shader.new()
		_vapour_shader.code = VAPOUR_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _vapour_shader
	mat.set_shader_parameter("a", 0.16 if _ads > 0.8 else 0.34)
	mat.set_shader_parameter("len", length)
	var tint := FXManager.tinted(Color(0.86, 0.91, 1.0), MythicCatalog.of(shooter_id, "trail"))
	mat.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	var trail := MeshInstance3D.new()
	trail.mesh = mesh
	trail.material_override = mat
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(trail)
	var side := dir.cross(Vector3.UP).normalized() if absf(dir.y) < 0.99 else Vector3.RIGHT
	trail.global_transform = Transform3D(Basis(side, dir, side.cross(dir)), from + dir * length * 0.5)
	var tw := trail.create_tween().set_parallel(true)
	tw.tween_property(trail, "scale", Vector3(7.0, 1.0, 7.0), 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "shader_parameter/a", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(trail.queue_free)

func trigger_reload(duration: float) -> void:
	_ready_now()
	_start_action("reload", maxf(0.5, _class_time("reload_time", duration)), _rounds() == 0)

# The player's own scene tells the plain weapon's time for a step of the reload; the match goes by the class's
func _class_time(step: String, told: float) -> float:
	return float(_spec[step]) if told == float(WeaponDB.get_spec(current_weapon_id).get(step, -1.0)) else told

# A weapon fed round by round: the match tells of every step as it begins ("start", or "port" for a round straight into an
# empty chamber; "shell" for each round; "end"), each a move of its own. "": stopped before its end, by a shot for one.
func reload_stage(stage: String, seconds: float) -> void:
	_ready_now()
	var open := not _stay.is_empty()
	if _act == "reload_port" or stage == "" and _rounds() > 0:
		_stay = {}                                           # the action has been shut
	if stage != "":
		_start_action("reload_" + stage, _class_time("reload_start" if stage == "port" else "reload_" + stage, seconds), open)
	elif _act.begins_with("reload"):
		_stop_action()

func trigger_inspect() -> void:
	if _kind == "knife":
		_knife.start(self, "inspect")
	elif _act == "" or _act.begins_with("idle"):
		_start_action("inspect", 0.0)

# GAME hook: aiming, sprinting or switching began, so an inspect in progress ends at once
func cancel_inspect() -> void:
	if _act == "inspect":
		_stop_action()
	elif _kind == "knife":
		_knife.cut("inspect")

# Extra calls the game may make (all optional): a knife swing's result, a grenade leaving the hand, bomb work
func notify_melee(hit: bool, heavy: bool = false, from_behind: bool = false) -> void:
	if _kind == "knife":
		_knife.result(self, hit, heavy, from_behind)

# the knife has met something: the hand jolts, the eye is knocked a little, the sound of it
func melee_bite(kick: Vector3, heavy: bool) -> void:
	_s_cam.kick(kick * 22.0)
	_s_act_rot.kick(Vector3(-kick.x, -kick.y, kick.z) * (9.0 if heavy else 6.0))
	_s_act_pos.kick(Vector3(0, 0, 0.7 if heavy else 0.4))
	_play("knife_hit", -2.0)

# the knife caught out of a spin: the weight of it arriving in the fist
func knife_stop() -> void:
	_s_act_rot.kick(Vector3(-16.0, 5.0, 9.0))
	_s_act_pos.kick(Vector3(0, -0.35, 0.15))

func trigger_heavy_attack() -> void:
	_ready_now()
	if _kind == "knife":
		if _act == "throw":
			_stop_action()
		_knife.start(self, "heavy")

# `type`: flash, smoke or molly (the model shown in the hand). Cuts whatever the hands were doing, bolt and reload
# included: the match has already put the throwable in the hand. `_low` is GAME's; there is one throw, overhand.
# A throwable's model in its pieces and the fingers closed on it, once: done while the match loads
func _ready_nade(type: String) -> bool:
	if _nade_grip.has(type):
		return true
	var path := "res://assets/models/weapons/%s.glb" % type
	if not ResourceLoader.exists(path):
		return false
	_nade_scene[type] = load(path) as PackedScene
	ThrowableVisual.pieces(type, type)
	if type == "molly":
		ThrowableVisual.whole("lighter")
		ThrowableVisual.fuel_material()
	var hold: Array = UtilityTunables.HOLD[type]
	_nade_grip[type] = [(hold[0] as Transform3D).translated(HandRig.PALM), HandRig.curl_deg(hold[1])]
	return true

func trigger_throw(type: String = "flash", _low: int = -1) -> void:
	if _act == "bomb":
		return
	_ready_now()
	_gun_away = _act == "throw" and is_instance_valid(_nade)  # (from one throwable to the next it does not come back in between)
	_start_action("throw", 0.66, false, "" if type == "flash" else "throw_" + type)
	throw_hold = false
	_priming = false
	_prime_t = 0.0
	_prime_did = 0
	_ring = 0.0
	_fuel_at = Vector3.ZERO
	_fuel_v = Vector3.ZERO
	_churn = 0.0
	_idle = 0.0
	_slosh.snap(Vector3.ZERO)
	_knife.owns_hands = false                                # the knife is away until the throw is over
	if _ready_nade(type):
		_nade_type = type
		_nade = _make_nade(type)
		_pivot.add_child(_nade)
		if type == "molly":
			(_nade.get_node("lighter") as Node3D).visible = false
		_nade.visible = false
		_nade_in_hand = _nade_grip[type][0]
		var held := Transform3D(_euler(UtilityTunables.HELD[type][1]), UtilityTunables.HELD[type][0])
		held.origin.z *= _lens()
		_poses["r_show"]["xf"] = held * _nade_in_hand.affine_inverse()
		for pose: String in ["r_show", "r_back", "r_low", "r_wide"]:
			_poses[pose]["curl"] = _nade_grip[type][1]

# As the hand holds it: the body, and pin, spoon, fuel and lighter as things of their own
func _make_nade(type: String) -> Node3D:
	var nade := _nade_scene[type].instantiate() as Node3D
	var cut := ThrowableVisual.pieces(type, type).duplicate()
	ThrowableVisual.mesh_in(nade).mesh = cut["body"]
	cut.erase("body")
	if type == "molly":
		cut["lighter"] = ThrowableVisual.whole("lighter")
	for piece: String in cut:
		var mi := MeshInstance3D.new()
		mi.name = piece
		mi.mesh = cut[piece]
		mi.material_override = ThrowableVisual.fuel_material() if piece == "fuel" else null
		nade.add_child(mi)
	_set_layer(nade)
	return nade

const NADE_WEIGHT := 0.8
const CARRY_AT := Vector3(0.24, -0.30, -0.14)       # what a held throwable swings about (camera space)
static var _nade_grip: Dictionary = {}                       # type -> [its place in the hand, the fingers round it]
static var _nade_scene: Dictionary[String, PackedScene] = {}
var _nade_in_hand := Transform3D.IDENTITY
var _nade_type := ""
var _gun_away := false
var _priming := false                                        # the free hand is at it
var _prime_t := 0.0
var _prime_did := 0                                          # how much of the prime's `do` list is done
var _ring := 0.0                                             # how far the pin's ring is turned flat
var _slosh := Spring3.new(UtilityTunables.SLOSH["freq"], UtilityTunables.SLOSH["damp"])     # how the fuel stands: rise along x and z
var _churn := 0.0                                            # how rough its surface is, 0..1
var _idle := 0.0                                             # 1 while a throwable is ready and there is nothing to do but wait
var _fuel_at := Vector3.ZERO
var _fuel_v := Vector3.ZERO

# GAME's hook: a picked throwable waits in the hand until released; pulling back follows throw_wind (0..1).
var throw_hold := false
var throw_wind := 0.0
func hold_throw(type: String) -> void:
	trigger_throw(type)
	throw_hold = _act == "throw"
	_priming = throw_hold
	throw_wind = 0.0

func release_throw(_low: bool) -> void:
	throw_hold = false

func cancel_throw() -> void:
	throw_wind = 0.0
	if _act == "throw":
		_stop_action()
		_take_out(float(_spec["draw_block"]))

# GAME's hook for a hit taken: `deg` is how far the aim was kicked (about 1 to 2.5), `dir` which way on screen
# (x right, y up). The weapon and the scope tube are thrown that way and settle in about 0.3 s; where the shot goes
# is GAME's aim, which this never touches.
func aim_punch(deg: float, dir: Vector2 = Vector2.UP) -> void:
	var d := dir.normalized() if dir.length() > 0.01 else Vector2.UP
	_s_recoil_rot.kick(Vector3(d.y, -d.x, randf_range(-0.4, 0.4)) * deg * 9.0 * (1.0 - _ads * 0.5))
	_s_recoil_pos.kick(Vector3(d.x * 0.05, d.y * 0.05, 0.10) * deg * (1.0 - _ads * 0.5))
	if _scope != null:
		_scope.kick(deg * 0.035)

func _clear_bomb_work() -> void:
	if is_instance_valid(_work):
		if _work.get_parent() == self:
			remove_child(_work)
		_work.queue_free()
	_work = null
	for ch in get_children():
		if ch is BombWork:
			remove_child(ch)
			ch.queue_free()

func set_bomb_work(active: bool, _progress: float = 0.0, defusing: bool = false) -> void:
	if active:
		if _act != "bomb" or not is_instance_valid(_work):
			_ready_now()
			_start_action("bomb", 0.0, false, "defuse" if defusing else "plant")
			_act_dur = 99.0                                      # (until the match says so)
			_knife.owns_hands = false
			_clear_bomb_work()
			_work = BombWork.new(self, defusing, melee_weapon_id)
			add_child(_work)
			_set_layer(_work)
	elif _act == "bomb" or _work != null:
		if is_instance_valid(_work):
			_work.leave(self)
		_stop_action()
		_take_out(float(_spec["draw_block"]))

func add_look_sway(mouse_delta: Vector2) -> void:
	_mouse += mouse_delta

func get_muzzle_offset_world(cam: Camera3D) -> Vector3:
	# where the muzzle appears on screen, pushed out into the world: tracers leave the barrel the player sees
	if _vm_cam != null and is_instance_valid(_model) and _anchor.get("muzzle") != null and is_inside_tree():
		var mp: Vector3 = (_anchor["muzzle"] as Node3D).global_position
		var local := _vm_cam.global_transform.affine_inverse() * mp
		if local.z < -0.05:
			var k := tan(deg_to_rad(_vm_cam.fov) * 0.5) / tan(deg_to_rad(cam.fov) * 0.5)
			var d := maxf(0.6, -local.z)
			return cam.global_transform * Vector3(local.x / -local.z * d / k * 1.0, local.y / -local.z * d / k, -d)
	return cam.global_position - cam.global_transform.basis.z * 0.75 + cam.global_transform.basis.x * (0.14 * (1.0 - _ads)) - cam.global_transform.basis.y * 0.08

# ---- actions -----------------------------------------------------------------------------------------------------

# Starts a move: the weapon's own when its set has one by that name (`dry`: the magazine's last round is gone), else one
# of the rig's. `seconds`: what the match gives it; 0 = as written. `variant`: another of the set's moves in its place.
func _start_action(name: String, seconds: float, dry: bool = false, variant: String = "") -> void:
	if _act == "throw" or _act == "bomb" or _work != null or is_instance_valid(_nade):
		_stop_action()                                       # the weapon and the hands come back first
	_clip = ViewClip.of(_stem, variant if variant != "" else name, dry)
	# (its own way only from rest, and from one step of a reload into the next)
	var own := _act.begins_with("reload_") if name.begins_with("reload_") else _act == "" or _act == name
	_blend_from_here(float(_clip.get("mix", MIX)) if own else MIX)
	if name == "shot" and _mix.has("parts"):
		(_mix["parts"] as Dictionary).erase("barrel")        # (the blow is not eased into)
	_index(int(_clip.get("index", 0)))
	_reset_parts()
	_act = name
	_act_t = 0.0
	_act_prev = 0.0
	_act_dur = seconds if _clip.is_empty() else float(_clip["dur"])
	_rate = 1.0 if _clip.is_empty() or seconds <= 0.0 else _act_dur / seconds

# whatever is on screen now fades into what comes next
func _blend_from_here(seconds: float = MIX) -> void:
	_mix_len = seconds
	if not (_seen["L"] as Array).is_empty():
		_mix = {"push": _seen["push"], "parts": (_seen["parts"] as Dictionary).duplicate(), "spin": _seen["spin"], "L": _seen["L"], "R": _seen["R"]}
		_mix_t = seconds

func _stop_action() -> void:
	_blend_from_here()
	if is_instance_valid(_nade):
		_nade.queue_free()
	_nade = null
	_clear_bomb_work()
	throw_hold = false
	throw_wind = 0.0
	_knife.owns_hands = _kind == "knife"
	_index()
	if _act_t >= _act_dur:
		if _act in ["reload", "reload_port", "reload_end"]:
			_stay = {}
		elif _clip.has("stay"):
			_stay = _clip["stay"]
	_act = ""
	_clip = {}
	if is_instance_valid(_model):
		_model.visible = true
	_reset_parts()
	_hand(true, "l_support", "l_support", 0.0)
	_hand(false, "r_grip", "r_grip", 0.0)

# A drum's pockets are all alike: it rests at the one it was last turned to. A move begins `on` pockets short of where it ends.
func _index(on: int = 0) -> void:
	if not _parts.has("drum"):
		return
	var seen: Transform3D = _seen["parts"].get("drum", _rest["drum"])
	var at := ((_rest["drum"] as Transform3D).basis.inverse() * seen.basis).get_euler().z
	var turn := Transform3D(Basis(Vector3.BACK, snappedf(at, TAU / 8.0) + on * TAU / 8.0), Vector3.ZERO)
	for rest: Dictionary in [_rest, _rest_in]:
		rest["drum"] = (rest["drum"] as Transform3D) * turn

func _reset_parts() -> void:
	for p: String in _parts:
		if not is_instance_valid(_parts[p]):
			continue
		(_parts[p] as Node3D).visible = not _props.has(p) and not (_stay.get(p, {}) as Dictionary).has("gone")

# every part of the weapon where the move, or the last round fired, has it
func _pose_parts() -> void:
	var moves: Dictionary = _clip.get("parts", {})
	var back := smoothstep(0.0, 1.0, _mix_t / _mix_len)
	for p: String in _parts:
		var to: Transform3D = _rest[p]
		var tab: Dictionary = moves.get(p, _stay.get(p, {}))
		if _coil > 0.0 and tab.is_empty() and _tune.has("CHARGE") and _tune["CHARGE"]["parts"].has(p):
			var m := ViewClip.at(_tune["CHARGE"]["parts"][p], _coil)
			var hum := (m[0] as Vector3) * _coil * randf_range(-0.09, 0.09)      # it trembles on its pins
			to = to * Transform3D(_euler(m[1]), (m[0] as Vector3) + hum)
		elif not tab.is_empty():
			var m := ViewClip.at(tab, _act_t)
			to = to * Transform3D(_euler(m[1]), m[0])
		if back > 0.0 and (_mix["parts"] as Dictionary).has(p):
			var was: Transform3D = _mix["parts"][p]
			if p == "cylinder":                              # six chambers, all alike: it goes to the nearest one
				var off := rad_to_deg((to.basis.orthonormalized().inverse() * was.basis.orthonormalized()).get_euler().z)
				was = to * Transform3D(Basis(Vector3.BACK, deg_to_rad(wrapf(off, -30.0, 30.0))), Vector3.ZERO)
			to = to.interpolate_with(was, back)
		if (_parts[p] as Node3D).visible:
			_seen["parts"][p] = to
		else:
			(_seen["parts"] as Dictionary).erase(p)              # (out of sight: it comes back where the next move has it)
		if (_parts[p] as Node3D).transform != to:
			(_parts[p] as Node3D).transform = to
	if _parts.has("string_l"):
		_pull_string()
	# the weapon alone turning about a point of it, on the trigger finger or a lever, while the hands stay where they are
	var turned := Transform3D.IDENTITY
	if _clip.has("spin"):
		var m := ViewClip.at(_clip["spin"], _act_t)
		var c: Vector3 = _clip["spin"]["about"]
		var b := _euler(m[1])
		turned = Transform3D(b, c - b * c + (m[0] as Vector3))
	if back > 0.0:
		turned = turned.interpolate_with(_mix["spin"], back)
	_seen["spin"] = turned
	_model.transform = turned
	# what glows: as the move says, or as far as it is charged
	for p: String in _lit:
		var keys: Array = _clip.get("glow", {}).get(p, [])
		var v := ViewClip.ev(keys, _act_t) if not keys.is_empty() else 1.0
		if keys.is_empty() and _coil > 0.0 and _tune.has("CHARGE"):
			v = ViewClip.ev(_tune["CHARGE"]["glow"], _coil) * randf_range(1.0 - 0.14 * _coil, 1.0)
		if _lit[p].emission_energy_multiplier != v:
			_lit[p].emission_energy_multiplier = v
		if p == _tune["GLOW"][0]:
			_fx.warm(_model.transform * WeaponView.local_xform(_model, _parts[p]).origin, v - 1.0)

# The Tormenta's thermal sits in a housing hinged over the optic. It stands open until the rifle comes up to the eye, or for as
# long as the thermal sees: then its spring throws it shut over the glass and its lamp comes on. What a move does with it (from
# open) holds as far as it is not shut.
func _swing_hood(delta: float) -> void:
	var how: Dictionary = _tune.get("THERMAL", {})
	if how.is_empty():
		return
	var was := _hood.value.x
	_hood.step(Vector3(1.0 if thermal_charge > 0.0 or _ads > lerpf(0.55, 0.1, _aim_way) else 0.0, 0, 0), delta)
	if _hood.value.x > 1.0:                                  # the glass stops it
		if _hood.velocity.x > 4.0:
			for e: Array in how["shut"]:
				_do(e)
		_hood.value.x = 1.0
		_hood.velocity.x *= -0.35
	elif was > 0.0 and _hood.value.x <= 0.0 and _hood.velocity.x < -4.0:
		for e: Array in how["opened"]:
			_do(e)
	var part := _parts["thermal"] as MeshInstance3D
	part.transform = part.transform.interpolate_with(_rest["thermal"] * Transform3D(_euler(Vector3(-float(how["open"]), 0, 0)), Vector3.ZERO), _hood.value.x)
	var keys: Array = _clip.get("glow", {}).get("thermal", [])
	var more := maxf(ViewClip.ev(keys, _act_t) - 1.0 if not keys.is_empty() else 0.0, float(how["lamp"]) * maxf(_hood.value.x, 0.0) * (1.0 + thermal_charge))
	_lamp.albedo_color = Color(more, more, more).linear_to_srgb()
	_fx.warm(_model.transform * WeaponView.local_xform(_model, part) * (how["bezel"] as Vector3), 0.6 * more)

# The Virote's string: a straight piece from each limb's wheel to the shuttle, wherever the three of them are
const STRING_END := 0.0085                          # to either side of the shuttle's middle
func _pull_string() -> void:
	for side: String in ["l", "r"]:
		var end := Vector3(-STRING_END if side == "l" else STRING_END, 0, 0)
		var was: Vector3 = (_rest["carriage"] as Transform3D) * end - (_rest["string_" + side] as Transform3D).origin
		var from: Vector3 = (_parts["limb_" + side] as Node3D).transform * (_parts["cam_" + side] as Node3D).position
		var now: Vector3 = (_parts["carriage"] as Node3D).transform * end - from
		var way := was.normalized()
		var more := way * (now.length() / was.length() - 1.0)
		var stretch := Basis(Vector3.RIGHT + more * way.x, Vector3.UP + more * way.y, Vector3.BACK + more * way.z)
		(_parts["string_" + side] as Node3D).transform = Transform3D(Basis(Quaternion(way, now.normalized())) * stretch, from)

# true once, on the frame the action's clock passes `t` seconds
func _at(t: float) -> bool:
	return _act_prev <= t and _act_t > t

# What a move's `do` list can ask for:
#   "snd", key, dB, speed, from, to   a piece of a recording (from, to: seconds in it)
#   "kick", cm, deg                   the weapon is jolted that far (Vector3 each) and comes back
#   "eye", deg                        the eye too
#   "case", size, speed, model        an empty case (a rifle's without `model`) flies out of the port (Vector3 m/s: right, up, back)
#   "brass", n                        n empties slide out of the cylinder, backwards
#   "fall", part, speed               the part drops out of the weapon; what the hand brings back is the next one
#   "spill", part, speed              the two halves of the part, left and right, drop out each on its own way (a pair of shells)
#   "vent", part, how much, where     steam and sparks out of it (`where`: Vector3, off its pivot)
#   "show" | "hide", part
# and in a throw's "prime":
#   "drop", piece, speed              the throwable's "pin" or "lighter" is let go of
#   "strike" | "catch" | "snuff"      the lighter's flame stands, the rag has it, the lighter is out
func _do(e: Array) -> void:
	var s := 1.0 - _ads * 0.75
	match e[1]:
		"snd": _play(e[2], e[3], e[4] if e.size() > 4 else 1.0, e[5] if e.size() > 5 else 0.0, e[6] if e.size() > 6 else -1.0)
		"kick":
			_s_act_pos.punch((e[2] as Vector3) * s)
			_s_act_rot.punch((e[3] as Vector3) * s)
		"eye":
			_s_cam.punch(e[2])
		"case":
			if _pivot.visible:                               # (nothing flies past the glass while scoped)
				_fx.eject_case(_model, _apos("eject"), e[2], e[3], e[4] if e.size() > 4 else "case_rifle")
		"brass": _fx.drop_brass(_pivot.transform * _model.transform * WeaponView.local_xform(_model, _parts["cylinder"]), e[2])
		"fall":
			if _parts.has(e[2]):
				if _pivot.visible:
					_fx.drop_part(_parts[e[2]], e[3])
				(_parts[e[2]] as Node3D).visible = false
				if _lit.has(e[2]):
					_spent = _lit[e[2]]
					_own_glow(e[2])
		"spill":
			if _parts.has(e[2]):
				if _pivot.visible:
					_fx.spill(_parts[e[2]], e[3])
				(_parts[e[2]] as Node3D).visible = false
		"vent":
			if _parts.has(e[2]) and _pivot.visible:
				_fx.vent(_model.transform * WeaponView.local_xform(_model, _parts[e[2]]) * Transform3D(Basis.IDENTITY, e[4] if e.size() > 4 else Vector3.ZERO), e[3])
		"show", "hide":
			if _parts.has(e[2]):
				(_parts[e[2]] as Node3D).visible = e[1] == "show"
		"drop": _drop_piece(e[2], e[3])
		"strike", "catch", "snuff": _light_up(e[1])
		"streak":                                            # what a burning rag leaves in the air behind a hard throw
			if is_instance_valid(_nade) and _nade.visible and _pivot.visible:
				_fx.spark(_nade.transform * Transform3D(Basis.IDENTITY, UtilityTunables.RAG_AT), 26, 0.95)

func _run_clip() -> Array:
	for e: Array in _clip.get("do", []):
		if _at(float(e[0])):
			_do(e)
	_track(true, _clip.get("L", [[0.0, "l_support"]]), _act_t)
	_track(false, _clip.get("R", [[0.0, "r_grip"]]), _act_t)
	var out := ViewClip.at(_clip.get("gun", {}), _act_t)
	# at the eye the weapon keeps still, whatever the hands do
	var s := 1.0 - (1.0 - smoothstep(0.0, 1.0, _give)) * float(_clip.get("aimed", 1.0))
	return [out[0] * s, out[1] * s, ViewClip.at(_clip.get("head", {}), _act_t)[1]]

# piecewise-smooth curve through [time, value] pairs
static func curve(keys: Array, t: float) -> float:
	if t <= keys[0][0]:
		return keys[0][1]
	for i in range(1, keys.size()):
		if t <= keys[i][0]:
			var u: float = (t - keys[i - 1][0]) / maxf(0.0001, keys[i][0] - keys[i - 1][0])
			u = u * u * (3.0 - 2.0 * u)
			return lerpf(keys[i - 1][1], keys[i][1], u)
	return keys[keys.size() - 1][1]

func _play(key: String, db: float = 0.0, speed: float = 1.0, from: float = 0.0, to: float = -1.0) -> void:
	var stream: AudioStream = AudioManager._pick_sfx(key)
	if stream == null:
		return
	var p := _snd[_snd_i]
	_snd_end[_snd_i] = _time + (to - from) / speed if to > from else -1.0
	_snd_i = (_snd_i + 1) % _snd.size()
	p.stream = stream
	p.volume_db = db + linear_to_db(maxf(0.001, GameConfig.sfx_volume))
	p.pitch_scale = speed
	p.play(from)

# Runs what is going on. Returns its push on the weapon and the eye: [metres, degrees, the eye's degrees]
func _run_action(delta: float) -> Array:
	for i in _snd.size():
		if _snd_end[i] > 0.0 and _time >= _snd_end[i]:
			_snd_end[i] = -1.0
			_snd[i].stop()
	_mix_t = maxf(0.0, _mix_t - delta)
	var out: Array = [Vector3.ZERO, Vector3.ZERO]
	if _act != "":
		_act_prev = _act_t
		var hold_t := lerpf(0.10, 0.215, clampf(throw_wind, 0.0, 1.0))
		_act_t = minf(_act_t + delta, hold_t) if throw_hold and _act == "throw" else _act_t + delta * _rate
		if _clip.has("loop") and _act_t >= float(_clip["dur"]):
			_act_t -= float(_clip["dur"])
			_act_prev = -0.0001
		if _work != null:
			_work.pose(_clip, _act_t)
		if not _clip.is_empty():
			out = _run_clip()
		if _act == "throw":
			_throw_parts(_act_t)
		if _act == "throw" and _clip.has("prime"):
			_make_ready(delta)
	if out.size() < 3:
		out.append(Vector3.ZERO)
	_hold_charge(delta, out)
	if _kind != "knife":
		_pose_parts()
		_swing_hood(delta)
	_free_hand(delta)
	if _mix_t > 0.0:
		var back := smoothstep(0.0, 1.0, _mix_t / _mix_len)
		for i in 3:
			out[i] = (out[i] as Vector3).lerp(_mix["push"][i], back)
	_seen["push"] = out
	if _act != "" and _act_t >= _act_dur + float(_clip.get("hold", 0.0)):
		_stop_action()
	return out

# The trigger held: the set's CHARGE is a move with the charge for its clock. A shot shows its own end of it.
func _hold_charge(delta: float, out: Array) -> void:
	var to := charge if _tune.has("CHARGE") and _act != "shot" else 0.0
	_coil = 0.0 if _act == "shot" else to if to > _coil else move_toward(_coil, to, delta / 0.09)
	if _coil <= 0.0 or not _tune.has("CHARGE"):
		return
	if _act == "inspect" or _act.begins_with("idle"):
		_stop_action()
	var m := ViewClip.at(_tune["CHARGE"]["gun"], _coil)
	var s := 1.0 - 0.8 * _ads
	var shake := 0.0 if GameConfig.reduce_motion or debug_freeze else _coil * _coil * s
	out[0] += (m[0] as Vector3) * s + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * 0.0007 * shake
	out[1] += (m[1] as Vector3) * s + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.22 * shake

# The free hand leaves a weapon that one hand can hold: it runs along with the legs, along the wall, on the ground of a slide
func _free_hand(delta: float) -> void:
	if _act != "" or _knife.owns_hands:
		_off_w = 0.0
		return
	var off := ""
	if _ads <= 0.0:
		if _stance == "wall_l" and _stem in BODY.WALL_LIGHT or _stance == "slide" and _stem in BODY.SLIDE_LIGHT:
			off = BODY.STANCE[_stance]["L"]
		elif _sprint > 0.0 and _stance == "" and _running:
			off = (_tune.get("CARRY", {}) as Dictionary).get("L", "")
	if off != "" and off != _off:
		if _off_w > 0.0:
			_blend_from_here(0.16)
		_off = off
	_off_w = move_toward(_off_w, 1.0 if off != "" else 0.0, delta / 0.20)
	var w := _off_w * _off_w * (3.0 - 2.0 * _off_w)
	_hand_l = {"a": "l_support", "b": _off, "w": w, "u": w, "open": 0.4}

# The free hand slaps down on the edge and pushes. Hands that are busy with the weapon stay on it: it is only thrown about
func _over_a_ledge() -> void:
	if _knife.owns_hands and (_knife.move == "" or _knife.move.begins_with("idle") or _knife.move.begins_with("inspect")):
		_knife._begin("mantle")
	elif not _knife.owns_hands and (_act in ["", "inspect"] or _act.begins_with("idle")):
		_start_action("mantle", 0.0)
	else:
		_jolt("ledge")

# one of the curves of sets/Body.gd, on top of everything (side -1: the other way round)
func _jolt(name: String, hard: float = 1.0, side: float = 1.0) -> void:
	if GameConfig.reduce_motion:
		hard *= float(BODY.JOLTS[name].get("calm", 0.0))
	if hard > 0.0:
		_jolts.append([BODY.JOLTS[name], 0.0, hard, side])

# What a throw (sets/Body.gd) does besides moving the arms: the weapon is out of sight while the throwable is in the
# hand, and comes back up from below when it has left.
func _throw_parts(t: float) -> void:
	if _kind == "knife" and t >= 0.46:
		_stop_action()
		_take_out(float(_spec["draw_block"]))                # the Karambit spins back into the hand
		return
	if _at(0.46):
		_s_base_pos.snap(_view["hip"] + Vector3(0.05, -0.32, 0.08))
		_s_base_rot.snap(Vector3(-0.9, 0.5, 0.3))
	if is_instance_valid(_model):
		_model.visible = t < 0.08 and not _gun_away or _act_prev >= 0.46        # (one frame later: by then it is down there)
	if is_instance_valid(_nade):
		if _at(0.30):
			_drop_piece("spoon", UtilityTunables.SPOON_OFF)
		_nade.visible = t >= 0.04 and t < 0.30               # _apply_hands puts it in the palm

# While a picked throwable waits, the free hand makes it ready (the clip's "prime"). A wind-up, a throw or a run has that hand at
# once. What a throw finds undone is done then and there; after a run it is begun again, or left if the pin was already out.
func _make_ready(delta: float) -> void:
	var how: Dictionary = _clip["prime"]
	var thrown := not throw_hold or throw_wind > 0.0
	var on := not thrown and not _running
	if on != _priming:
		_blend_from_here(UtilityTunables.PRIME_BACK if on else UtilityTunables.PRIME_CUT)
		_priming = on
	_prime_t = _prime_t + delta if on else 9.0 if thrown or _prime_did > 0 else 0.0
	var todo: Array = how["do"]
	while _prime_did < todo.size() and _prime_t >= float(todo[_prime_did][0]):
		if on or not todo[_prime_did][1] in ["kick", "eye", "snd"]:
			_do(todo[_prime_did])
		_prime_did += 1
	if on:
		_track(true, how["L"], _prime_t)

# The free hand has the pin by its ring, which it turned flat to take it, or the lighter: that goes where the hand goes
func _take_along() -> void:
	var from: String = _hand_l["a"]
	var pin := _nade.get_node_or_null("pin") as Node3D
	if pin != null and pin.visible:
		var hold := "l_ring_" + _nade_type
		var has := from in [hold, "l_tug_" + _nade_type, "l_strain_" + _nade_type, "l_pull_" + _nade_type]
		if has or _hand_l["b"] == hold:
			_ring = maxf(_ring, 1.0 if has else smoothstep(0.55, 1.0, _hand_l["w"]))
		var at: Vector3 = UtilityTunables.PIN_AT[_nade_type]
		var turn := Basis(Vector3.RIGHT, PI * 0.5 * _ring)
		pin.transform = (_in_left(hold) if has or _ring >= 1.0 and _priming else Transform3D.IDENTITY) * Transform3D(turn, at - turn * at)
	var lighter := _nade.get_node_or_null("lighter") as Node3D
	if lighter != null and not lighter.has_meta("gone"):
		lighter.visible = _priming and _prime_t > 0.09       # (fetched from below)
		lighter.transform = _in_left("l_flint")

# Where a thing is that the left hand holds as in that pose, in the throwable's space
func _in_left(pose: String) -> Transform3D:
	return _nade.transform.affine_inverse() * M * (_seen["L"][0] as Transform3D) * (_poses[pose]["xf"] as Transform3D).affine_inverse() * M

func _drop_piece(piece: String, v: Vector3) -> void:
	var part := _nade.get_node_or_null(piece) as Node3D if is_instance_valid(_nade) else null
	if part == null:
		return
	part.set_meta("gone", true)
	if part.visible:
		if _nade.visible and _pivot.visible:
			_fx.drop_part(part, v)
		part.visible = false

func _light_up(what: String) -> void:
	var lighter := _nade.get_node_or_null("lighter") as Node3D if is_instance_valid(_nade) else null
	if lighter == null:
		return
	var seen := _nade.visible and _pivot.visible
	match what:
		"strike":
			_fx.light_lighter(lighter)
			if seen and lighter.visible:
				_fx.spark(_nade.transform * lighter.transform * Transform3D(Basis.IDENTITY, UtilityTunables.LIGHTER_FLAME), 22, 0.42)
		"catch":
			_fx.light_rag(_nade)
			if seen:
				_fx.spark(_nade.transform * Transform3D(Basis.IDENTITY, UtilityTunables.RAG_AT), 18, 0.55)
		"snuff":
			lighter.get_node("Flame").queue_free()

# The fuel stays level in the world however the bottle is held, and every jerk of the hand sets it swinging
func _slop(delta: float) -> void:
	if delta <= 0.0:                                         # (time stands still: a trailer's, or a pause)
		return
	var at := _nade.global_transform if is_inside_tree() else _pivot.transform * _nade.transform      # (the feet and the turn of the head are in it too)
	var v := (at.origin - _fuel_at) / delta if _fuel_at != Vector3.ZERO and at.origin.distance_to(_fuel_at) < 1.0 else _fuel_v
	var how := UtilityTunables.SLOSH
	var jerk := at.basis.inverse() * (v - _fuel_v).limit_length(60.0 * delta)
	_slosh.kick(Vector3(-jerk.x, 0.0, -jerk.z) * pow(TAU * _slosh.freq, 2.0) / 9.8 * float(how["jerk"]))
	_fuel_at = at.origin
	_fuel_v = v
	var up := _nade.global_basis.inverse() * Vector3.UP
	var tilt := _slosh.step(Vector3(-up.x, 0.0, -up.z) / maxf(up.y, 0.3), delta).limit_length(float(how["most"]))
	var fuel := ThrowableVisual.fuel_material()
	fuel.set_shader_parameter("tilt", Vector2(tilt.x, tilt.z))
	_churn = move_toward(_churn, clampf(_slosh.velocity.length() / 5.0, 0.0, 1.0), delta * (9.0 if _slosh.velocity.length() > _churn * 5.0 else 1.6))
	fuel.set_shader_parameter("stir", _churn)
	fuel.set_shader_parameter("phase", fmod(_time * 9.0, TAU * 10.0))
	fuel.set_shader_parameter("lit", clampf(_fx.rag_light(), 0.0, 1.6))

# ---- every frame -------------------------------------------------------------------------------------------------

func update_viewmodel(delta: float, ads_progress: float, move_speed: float, grounded: bool, wallrun_side: float, sliding: bool, boosting: bool) -> void:
	delta = minf(delta, 0.05)
	if _swap_t >= 0.0:
		_swap_t -= delta
		if _swap_t <= 0.0:                                     # the old weapon is down, the new one comes up
			var used := float(KnifeMoves.CLIPS["away"]["dur"]) if _kind == "knife" else _act_dur
			_swap_t = -1.0
			_swap()
			_take_out(float(_spec["draw_block"]) - used)
	# a Reactive Core burns as hot as whoever is on the screen has killed in this life
	var kills: float = MatchManager.shown(MatchManager.watched_id if MatchManager.watched_id != "" else MatchManager.local_id).get("kill_streak", 0)
	_heat = move_toward(_heat, kills, delta * maxf(4.0, absf(kills - _heat) * 2.0))
	SkinCatalog.feed(_model, _heat)
	var knock: Vector3 = _s_cam.step(Vector3.ZERO, delta) + (_knife.eye if _knife.owns_hands else _seen["push"][2])
	if GameConfig.reduce_motion:                               # (whatever it was that knocked)
		knock = Vector3.ZERO
	# the knock goes on the player's own camera only: a tool or spectator camera is never touched
	var own := _own_cam()
	if own != null:
		own.rotation = Vector3(deg_to_rad(knock.x), deg_to_rad(knock.y), deg_to_rad(knock.z)) if knock.length() > 0.01 else Vector3.ZERO
	_sync_camera()
	if _kind == "knife":
		ads_progress = 0.0
	_time += delta
	_ads = ads_progress
	var scoped_weapon: bool = WeaponDB.call("is_scoped", current_weapon_id) if WeaponDB.has_method("is_scoped") else str(_spec["scope"]) != ""
	var scoped: bool = scoped_weapon and ads_progress >= WeaponDB.SCOPE_IN
	if _scope != null:
		_scope.update(delta, _view.get("optic", {}), ads_progress if scoped_weapon else 0.0, scoped, _mouse, Feel.bob(_bob_phase, 0.0 if GameConfig.reduce_motion else _pace * 0.04), "bolt" if _act == "shot" and not _spec.get("semi_auto", false) else _act, current_weapon_id)
	_pivot.visible = not scoped or _scope._open < 0.4               # (the glass has to be there first)
	if _sight != null and _world_cam != null:
		_sight.look(_vm_cam.fov, _world_cam.fov)

	# vertical motion of the eye: jump, fall, land
	var cam_y := _vm_cam.global_position.y if _vm_cam != null else 0.0
	_vy = lerpf(_vy, (cam_y - _last_cam_y) / maxf(delta, 0.001), 1.0 - exp(-18.0 * delta))
	_last_cam_y = cam_y
	if absf(_vy) > 40.0:
		_vy = 0.0                                             # a teleport, not a fall
	var calm := GameConfig.reduce_motion or debug_freeze         # nothing breathes, floats or shakes by itself (the feet: _stir)
	var told := game_vel != Vector3.ZERO
	var vel := game_vel if told else Vector3(0.0, _vy, -move_speed)
	if not grounded:
		_air_time += delta
		_fall = minf(_fall, vel.y)
	# a throwable is as light in the hand whatever rifle was put away for it
	var w: float = NADE_WEIGHT if _act == "throw" and _act_t < 0.46 else _view.get("weight", 1.0)
	var heft := 0.55 + 0.45 * w                          # how much of every knock a weapon of this weight shows
	var stance := ""
	if absf(wallrun_side) > 0.1:
		stance = "wall_r" if wallrun_side > 0.0 else "wall_l"
	elif sliding:
		stance = "slide"
	elif not grounded:
		stance = "air"
	var landed := grounded and not _was_grounded
	if landed:                                                 # as hard as it came down (1 = off a jump); coming in fast, it thumps
		_jolt("land", clampf(-_fall / 8.0 if _fall < -1.0 else _air_time * 1.6, 0.35, 1.7) * (1.0 + 0.7 * _speed_fx()) * heft)
		var deep := clampf((-_fall - 8.5) / 7.0, 0.0, 1.25)
		if deep > 0.0:
			_jolt("thud", deep * heft)
		_s_act_pos.kick(Vector3(0, 0, 1.2 * _speed_fx() * heft))
	if grounded:
		_air_time = 0.0
		_fall = 0.0
		_leapt = false
	elif not _leapt and _vy > 0.5 and stance == "air" and not mantling:
		_leapt = true
		_jolt("jump", heft * (clampf(vel.y / 7.0, 0.6, 1.4) if told else 1.0))
	if stance != _stance:
		if stance.begins_with("wall"):
			_jolt("wall", heft, wallrun_side)
			_leapt = true
		elif _stance.begins_with("wall") and stance == "air":
			_jolt("off", heft, 1.0 if _stance == "wall_r" else -1.0)
		elif stance == "slide":
			_jolt("slide", heft * clampf(move_speed / 9.0, 0.7, 1.25))
		elif _stance == "slide" and stance == "":
			_jolt("rise", heft)
		_stance = stance
	if boosting != _was_boosting and (boosting or not grounded):
		_jolt("boost" if boosting else "boost_off", clampf(heft, 0.9, 1.1)) # (the suit holds it: a heavy one moves little more)
	_was_boosting = boosting
	if mantling and not _was_mantling:
		_over_a_ledge()
	_was_mantling = mantling
	_was_grounded = grounded
	_s_air.freq = 3.6 / sqrt(maxf(0.5, w))

	# GAME hook: the match's own sprinting flag when it gives one (-1 = not told: guess from the speed)
	var running: bool = (game_sprinting == 1) if game_sprinting >= 0 else move_speed > 6.0
	var inspecting_now := _act == "inspect" or (_kind == "knife" and _knife.move.begins_with("inspect"))
	var sprint_now := grounded and running and ads_progress <= 0.0 and not sliding and not inspecting_now and (_act in ["", "draw", "away", "mantle"] or _act.begins_with("idle") or throw_hold)
	# into the carry quickly; out of it over the weapon's sprint-out time, before it is back on the hip
	_sprint = move_toward(_sprint, 1.0 if sprint_now else 0.0, delta / (0.20 if sprint_now else float(WeaponDB.WEAPONS.get(current_weapon_id, {}).get("sprint_out", 0.16 + 0.10 * w))))
	# the first step of a run throws it across, the last one lets it swing on (hands that are busy have it steady)
	if sprint_now != _running and not landed and stance == "" and _act == "" and ads_progress <= 0.0:
		_jolt("dash" if sprint_now else "halt", heft)
	_running = sprint_now
	var run := _sprint * _sprint * (3.0 - 2.0 * _sprint)
	# aiming ends an inspect at once; running lets it play on top of the stride
	if ads_progress > 0.0 and _act == "inspect":
		_stop_action()
	_fidget(delta, grounded and move_speed < 0.3 and ads_progress <= 0.0 and not sliding)
	var hip: Vector3 = _view["hip"]
	var hip_rot: Vector3 = _view.get("hip_rot", Vector3(0.5, 2.2, -1.8))
	var pos := hip
	var rot := hip_rot
	# aiming: the eye anchor comes to the eye
	var eye := _apos("eye")
	var ads_pos := -eye + Vector3(0, 0, float(_view.get("ads_back", 0.0)))
	# The game's aim clock is the only clock: the weapon is on the eye when ads_progress reaches 1 and back at the
	# hip when it reaches 0. Going up, most of the travel comes early so it never feels late; going down it is let
	# sink and comes to rest at the hip, where the hand is already on the bolt.
	var aim_moving := absf(ads_progress - _ads_prev) > 0.00001
	var aim_begins := aim_moving and _ads_prev <= 0.0
	if aim_moving:
		_aim_way = 1.0 if ads_progress > _ads_prev else 0.0
		if _ads_prev <= 0.0 or _ads_prev >= 1.0:               # at either end the two ways are one
			_aim_in = _aim_way
	_ads_prev = ads_progress
	_aim_in = move_toward(_aim_in, _aim_way, delta / 0.06)
	var a := lerpf(smoothstep(0.0, 1.0, ads_progress), 1.0 - (1.0 - ads_progress) * (1.0 - ads_progress), _aim_in)
	# a firm aim holds a move still; let go of, the weapon is free for the whole of it before the sights are down
	_give = move_toward(_give, 1.0 if _aim_way == 0.0 else 1.0 - a, delta / 0.10)
	pos = pos.lerp(ads_pos, a)
	rot = rot.lerp(Vector3.ZERO, a)
	var hipness := 1.0 - a
	if _act != "bomb":
		# above sprint speed the weapon is pulled back and tucked in against the body
		var fast := _speed_fx() * hipness
		pos += Vector3(-0.018, -0.03, 0.075) * fast
		rot += Vector3(-5.0, 9.0, 7.0) * fast
		# the sprint carry, each weapon in its own way
		var how: Dictionary = _tune.get("CARRY", {"pos": _view.get("sprint_pos", Vector3(-0.075, -0.045, 0.05)), "rot": _view.get("sprint_rot", Vector3(-10.0, 46.0, 20.0))})
		var loose := run * hipness * hipness                       # (nothing of the run is left at the eye, whichever is over first)
		pos += (how["pos"] as Vector3) * loose
		rot += (how["rot"] as Vector3) * loose
		# on its way to the eye and back it does not go in a straight line
		var arc: Dictionary = _tune.get("AIM", {})
		if not arc.is_empty() and ads_progress > 0.0 and ads_progress < 1.0:
			var up := ViewClip.at(arc["in"], ads_progress)
			var down := ViewClip.at(arc.get("out", {}), ads_progress)
			pos += (down[0] as Vector3).lerp(up[0], _aim_in)
			rot += (down[1] as Vector3).lerp(up[1], _aim_in)
		if _stance != "" and _kind != "knife":                      # (the Karambit has hands of its own for each)
			# (as the carry of the run lets go of it; a slide lies lower the faster it is)
			var deep := hipness * (1.0 - run) * (clampf(0.55 + 0.05 * move_speed, 0.6, 1.1) if _stance == "slide" else 1.0)
			pos += (BODY.STANCE[_stance]["pos"] as Vector3) * deep
			rot += (BODY.STANCE[_stance]["rot"] as Vector3) * deep
	_s_base_pos.freq = 5.6 / sqrt(w)
	_s_base_rot.freq = 5.6 / sqrt(w)
	# while aiming the weapon tracks the eye tightly: no lag between the sights and the shot
	var base_pos := _s_base_pos.step(pos, delta).lerp(pos, a * a)
	var base_rot := _s_base_rot.step(rot, delta).lerp(rot, a * a)
	# (out of a run or a landing it is not where it is carried yet: what is missing is made up on the way, not at once)
	_aim_since += delta
	if aim_begins:
		_aim_from = [_s_base_pos.value - pos, _s_base_rot.value - rot]
		_aim_since = 0.0
	if aim_moving:
		_s_base_pos.snap(pos)
		_s_base_rot.snap(rot)
		var late := (1.0 - smoothstep(0.0, 0.12, _aim_since)) * hipness
		base_pos = pos + _aim_from[0] * late
		base_rot = rot + _aim_from[1] * late

	# the stride: one turn of _bob_phase for two footfalls, in step with the player's own feet when they are known
	var on_wall := _stance.begins_with("wall")
	var moving := (grounded and not sliding or on_wall) and move_speed > 0.6
	var feet: Variant = _host.get("_bob_phase") if is_instance_valid(_host) else null
	if feet is float and feet != _host_phase:
		_bob_phase = feet
		_host_phase = feet
	elif moving:
		_bob_phase += delta * PI * clampf(move_speed / 2.3, 1.3, 3.7)
	# (it grows with the pace and dies away with it: the last swing is let run out)
	_pace = lerpf(_pace, clampf(move_speed / 3.9, 0.4, 1.4) * _stir() if moving else 0.0, 1.0 - exp(-11.0 * delta))
	var strides: Dictionary = {} if _act == "throw" else _tune          # (a throwable is not swung like the gun it replaced)
	var walk := ViewClip.wave(BODY.WALL if on_wall else strides.get("WALK", WALK), _bob_phase)
	var hand := Vector3(-1.0 if on_wall and wallrun_side < 0.0 else 1.0, 1.0, 1.0)
	var sprint := ViewClip.wave(strides.get("RUN", RUN), _bob_phase)
	_s_bob_pos.freq = 7.0 / sqrt(maxf(0.6, w))
	_s_bob_rot.freq = 7.0 / sqrt(maxf(0.6, w))
	_s_bob_pos.step((walk[0] as Vector3 * hand).lerp(sprint[0], run) * _pace, delta)
	_s_bob_rot.step((walk[1] as Vector3 * Vector3(1.0, hand.x, hand.x)).lerp(sprint[1], run) * _pace, delta)

	# Which way the feet go: the arms take it up late, are laid into it, and run on for a moment when the feet stop.
	# None of it is left at the eye, nor of the stride.
	var way := Vector3.ZERO
	if _act != "bomb" and _stance in ["", "air"]:
		var firm := (1.0 if _stance == "" else 0.6) * (1.0 - 0.5 * run)
		way = Vector3(clampf(vel.x / MoveSim.WALK_SPEED, -1.4, 1.4) * firm, 1.0 if game_crouching and _stance == "" else 0.0, clampf(-vel.z / MoveSim.WALK_SPEED, -1.4, 1.4) * firm) * _stir()
	_s_lean.freq = 2.7 / sqrt(w)
	_s_lean.step(way, delta)
	var lean_pos := Vector3.ZERO
	var lean_rot := Vector3.ZERO
	for i in 3:
		var l: Array = BODY.LEAN[["side", "low", "ahead"][i]]
		var late := _s_lean.velocity[i] / 8.0                       # (about 1 at the most when the feet start or stop at once)
		lean_pos += ((l[0] as Vector3) * _s_lean.value[i] + (l[2] as Vector3) * late) * hipness
		lean_rot += ((l[1] as Vector3) * _s_lean.value[i] + (l[3] as Vector3) * late) * hipness

	# in the air it lags behind the way the body is steered, more so while the thrusters carry both
	var flies := Vector3(clampf(vel.x / 9.0, -1.2, 1.2), clampf(-vel.z / 9.0, -1.2, 1.2), 0.0) * (0.55 + 0.45 * _burn) if told and _stance == "air" else Vector3.ZERO
	_s_drift.step(flies * _stir(), delta)
	for i in 2:
		var d: Array = BODY.DRIFT[["right", "ahead"][i]]
		lean_pos += (d[0] as Vector3) * _s_drift.value[i] * hipness
		lean_rot += (d[1] as Vector3) * _s_drift.value[i] * hipness

	# breathing and the small tremor of a held weapon (slower and deeper when heavy)
	var br := 0.0 if calm else 1.0
	var breath := sin(_time * 1.55) * br
	var breathe_pos := Vector3(sin(_time * 0.83 + 1.0) * 0.0012 * br, breath * 0.0026, 0.0) * (1.0 - a * 0.75)
	var breathe_rot := Vector3(breath * 0.55 + sin(_time * 2.9) * 0.12, sin(_time * 0.71) * 0.4, sin(_time * 1.13) * 0.35) * (1.0 - a * 0.8) * br

	# sway: the weapon trails the turn of the head and catches up
	var m := _mouse
	_mouse = Vector2.ZERO
	var most := 360.0 * delta                                 # (so much a second, at any frame rate)
	var turn := Vector3(clampf(-m.y * 0.06, -most, most), clampf(-m.x * 0.06, -most * 1.17, most * 1.17), clampf(-m.x * 0.045, -most, most))
	# heavier: dragged further behind the turn and slower to catch up
	_s_sway.freq = 4.4 / sqrt(w)
	_s_sway.kick(turn * -1.8 * (0.6 + 0.5 * w) * (1.0 - a * 0.7))
	# at speed it leans into the turn with the body
	_s_sway.kick(Vector3(0, 0, turn.y * 2.6 * _speed_fx()))
	var sway := _s_sway.step(Vector3.ZERO, delta)

	# falling and landing
	var air := _s_air.step(Vector3(0, 0.0 if calm else clampf(-_vy * 0.0035, -0.03, 0.03), 0), delta)
	# While the thrusters burn the suit carries the weapon: it floats a little higher, hardly sags with the climb, and hums
	# too finely to be seen as shaking. At the eye there is no float and no hum, and whatever else moves it is held off too
	_burn = lerpf(_burn, 1.0 if boosting and not debug_freeze else 0.0, 1.0 - exp(-16.0 * delta))
	var steady := 1.0 - 0.85 * a * _burn
	var carried := 1.0 - 0.6 * _burn
	var hum := 0.0 if calm else _burn * hipness
	var float_pos := Vector3(sin(_time * 43.0) * 0.0005 * hum, 0.0043 * _burn * hipness + sin(_time * 61.0 + 1.0) * 0.0004 * hum, 0.0)
	var float_rot := Vector3(sin(_time * 61.0 + 2.4), 0.0, sin(_time * 43.0 + 0.7)) * 0.095 * hum
	# the ground of a slide is felt in the arms; the faster the slide, the more, and it bumps along
	_grit = move_toward(_grit, clampf(move_speed / 10.0, 0.0, 1.0) if sliding and move_speed > 2.0 and not calm else 0.0, delta / 0.10)
	_rumble = move_toward(_rumble, 0.0 if calm else 0.7 * _grit, delta / 0.08)
	var shake := Vector3(sin(_time * 71.0) + sin(_time * 113.0 + 1.0), sin(_time * 83.0 + 2.0), sin(_time * 97.0 + 4.0) + sin(_time * 61.0)) * _rumble * (1.0 - a * 0.8) * (0.35 + 0.25 / w)
	var bumps := _grit * (1.0 - a * 0.8)
	lean_pos += Vector3(0.0030 * (sin(_time * 9.1) + 0.6 * sin(_time * 15.7 + 1.0)), 0.0034 * (sin(_time * 11.3 + 2.0) + 0.5 * sin(_time * 19.0)), 0.0) * bumps
	lean_rot += Vector3(0.9 * sin(_time * 10.1 + 1.0), 0.6 * sin(_time * 6.7), 1.3 * sin(_time * 7.3) + 0.8 * sin(_time * 13.0 + 0.5)) * bumps
	# and what has just happened to the body, all of it added up
	var jolt: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for j: Array in _jolts:
		j[1] += delta
		var v := ViewClip.at(j[0], j[1])
		var left := float(j[2]) * lerpf(1.0, j[0].get("eye", 0.3), a) * steady
		jolt[0] += (v[0] as Vector3) * Vector3(j[3], 1, 1) * left
		jolt[1] += (v[1] as Vector3) * Vector3(1, j[3], j[3]) * left
	if not _jolts.is_empty() and float(_jolts[0][1]) > 1.0:
		_jolts.pop_front()

	var rp := _s_recoil_pos.step(Vector3.ZERO, delta)
	var rr := _s_recoil_rot.step(Vector3.ZERO, delta)
	var act := _run_action(delta)
	var ap := _s_act_pos.step(Vector3.ZERO, delta)
	var ar := _s_act_rot.step(Vector3.ZERO, delta)

	if _knife.owns_hands:
		_knife.update(self, delta)

	# what the body does to whatever the hands hold
	var body_pos := _s_bob_pos.value * hipness + breathe_pos + Vector3(sway.y * -0.0009, sway.x * 0.0009, 0.0) * (0.5 + 0.5 * w) + air * (1.0 - a * 0.6) * steady * carried + ap * 0.01 + jolt[0] + shake * 0.0009 + float_pos + lean_pos
	var body_rot := _s_bob_rot.value * hipness + breathe_rot + sway * (1.0 - a * 0.5) + Vector3(0.0 if calm else -_vy * 0.35, 0, 0).clampf(-6.0, 6.0) * hipness * carried + rr + ar + jolt[1] + shake * 0.45 + float_rot + lean_rot
	if _act == "throw":
		# the forearm turns about its middle; in a run the hand is drawn in and down
		var ready := ViewClip.at(_clip["prime"]["hand"] if _priming and _clip.has("prime") else {}, _prime_t)
		# ready, it waits: each of them hangs in the hand in its own way
		_idle = move_toward(_idle, 1.0 if not calm and throw_hold and throw_wind <= 0.0 and _prime_t > 0.66 and not _running else 0.0, delta / 0.45)
		if _idle > 0.0 and _clip.has("ready"):
			var hangs: Dictionary = _clip["ready"]
			var six: Array[float] = []
			for letter: String in ["x", "y", "z", "p", "t", "r"]:
				var how: Array = hangs.get(letter, [0.0, 0.0, 0.0])
				six.append(float(how[0]) * _idle * sin(_time * TAU * float(how[1]) + float(how[2])))
			ready[0] += Vector3(six[0], six[1], six[2])
			ready[1] += Vector3(six[3], six[4], six[5])
		var cr := body_rot + Vector3(-5.0, 7.0, 6.0) * run + (ready[1] as Vector3)
		var cb := Basis.from_euler(Vector3(deg_to_rad(cr.x), deg_to_rad(cr.y), deg_to_rad(cr.z)), EULER_ORDER_YXZ)
		_carry = Transform3D(cb, CARRY_AT - cb * CARRY_AT + body_pos + Vector3(-0.01, -0.02, 0.03) * run + (ready[0] as Vector3))
	var p := base_pos + body_pos + rp * 0.01 + (act[0] as Vector3)
	var r := base_rot + body_rot + (act[1] as Vector3)
	# recoil turns the weapon about the grip, not about its own origin floating in space
	var basis := Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z)), EULER_ORDER_YXZ)
	_pivot.transform = Transform3D(basis, p)
	_apply_hands()
	if _nade_type == "molly" and is_instance_valid(_nade):
		_slop(delta)
	_fx.update(delta)

# Standing about with nothing to do, the hands find something: every weapon has a habit or two (idle_a, idle_b)
func _fidget(delta: float, calm: bool) -> void:
	if not calm:
		_knife.cut("idle")
		if _act.begins_with("idle"):
			_stop_action()
	if not calm or _act != "" or _knife.move != "" or debug_freeze:
		_still = maxf(_still, 6.0)
		return
	_still -= delta
	if _still <= 0.0:
		_still = randf_range(7.0, 14.0)
		if _kind == "knife":
			_knife.start(self, "idle")
			return
		var habit := "idle_a" if randf() < 0.5 else "idle_b"
		if not ViewClip.of(_stem, habit).is_empty():
			_start_action(habit, 0.0)

# for screenshots and tests
func debug_set_action_time(name: String, t: float, dur: float = 0.0) -> void:
	if name == "":
		_stop_action()
		return
	if _act != name:
		_start_action(name, dur if dur > 0.0 else 1.0)
	_act_prev = _act_t
	_act_t = t
