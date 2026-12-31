class_name PlayerController
extends CharacterBody3D
## The local player: turns keys and mouse into the inputs the match simulation runs on, and draws the result from
## the player's eyes (camera feel, first-person weapon). It decides nothing: movement, shots and hits all happen
## in MatchManager, the same way for a player, a bot and someone on the network.

signal hud_updated(state: Dictionary)
signal hit_confirmed(killed: bool, headshot: bool)
signal damage_taken(from_pos: Vector3, amount: int)
## The weapon inspect: started by its key, cancelled the moment the player aims, fires, reloads, sprints, switches
## or throws. It never blocks any of them.
## For the arms: the local player's feet left the ground, came down (impact in m/s), took a step.
signal jumped
signal landed(impact: float)
signal stepped(left_foot: bool)
signal inspect_started
signal inspect_cancelled
signal chain_kept(kind: String, speed: float) # a movement chain made in time: slide_jump, wall_jump, land_slide

## Kept for the map tools, which read the walking speed here.
const WALK_SPEED := MoveSim.WALK_SPEED
const AVATAR_PATH := "res://scripts/chars/Avatar.gd"
const AVATAR_STATE_PATH := "res://scripts/chars/AvatarState.gd"
const Arc := preload("res://scripts/fx/GrenadeArc.gd")

var combatant_id: String = "p1"
var map_builder: Node
var fx_manager: Node

var head: Node3D
var camera: Camera3D
var vm_canvas: CanvasLayer
var vm_viewport: SubViewport
var vm_camera: Camera3D
var viewmodel: ViewmodelRig
var avatar: Node
var _avatar_state: RefCounted
var _hit_areas: Array = []

# Where the player looks (radians; yaw 0 looks down -Z)
var yaw: float = 0.0
var pitch: float = 0.0
var input_locked: bool = false
## Something else holds the keys (the automatic test client): func() -> MoveInput (or null), called once a tick.
var input_override: Callable = Callable()

# Read by the interface and the weapon view
var primary_weapon: String = ""
var secondary_weapon: String = "shrike"
var melee_weapon: String = "knife"
var active_slot: String = "secondary" # primary, secondary or melee
var ads_progress: float = 0.0
var is_crouching: bool = false
var is_sliding: bool = false
var is_wallrunning: bool = false
var is_boosting: bool = false
var wallrun_side: float = 0.0 # -1 wall on the left, +1 on the right
var speed: float = 0.0        # over the ground, m/s
var grounded: bool = true
var inspecting: bool = false
const INSPECT_SEC := 3.4
var _inspect_t: float = 0.0
var _inspect_p: bool = false

# Killcam and watching team-mates
var in_killcam: bool = false # from the death to the end of the killcam
var spectating_id: String = ""
const DEATH_KEYS_SEC := 0.8  # after dying before a key counts: the fight's last presses skip nothing
const DEATH_VIEW_SEC := 3.2  # lying there when no killcam follows
const DEATH_EYE_M := 0.2     # the eyes above the floor in the end
var _dead_t: float = 0.0
var _dead_look := Vector3.ZERO # pitch, yaw, and which way the head rolls
var _dead_eye := Vector3.ZERO
var _dead_floor: float = 0.0
var _killcam_asked: bool = false
var _watch_key: String = ""            # whose eyes, and in what: a change starts the view afresh
var _vm_hidden_by_death: bool = true   # re-shown on the first alive frame if a stale dead frame beat a respawn snapshot
var _watch_sight: float = 0.0          # how far on the sight the killing shot of a replay was fired
var _watch_land := Vector2(0.0, 9.0)   # how hard the watched player last landed (m/s), and how long ago
var _watch_fall: float = 0.0
var _last_yaw: float = 0.0
## How far above sprint speed the player is moving: 0 at a sprint, 1 at the speed cap. For the weapon tuck and the screen.
var speed_fx: float = 0.0

# Presses wait here until the next simulation tick takes them
var _jump_p: bool = false
var _crouch_p: bool = false
var _fire_p: bool = false
var _menu_click: bool = false # the button went down on a menu and is not up yet
var _reload_p: bool = false
var _slot: String = ""
var _throw: String = ""
var _nade_shown: String = "" # the throwable the weapon view is holding
var _arc := Arc.new()        # where it would fly
var _streak: bool = false
var _drop_bomb_p: bool = false

# Camera feel
var _eye_h: float = MoveSim.EYE_HEIGHT
var _smooth_y: float = 0.0
var _bob_phase: float = 0.0
var _bob_amount: float = 0.0
var _roll := Spring3.new(Feel.ROLL_FREQ, Feel.ROLL_DAMP) # the lean of the head (x, radians)
var _trauma: float = 0.0
var _kick_pitch: float = 0.0
var _kick_yaw: float = 0.0
var _kick_want_pitch: float = 0.0
var _kick_want_yaw: float = 0.0
var _flinch := Vector3.ZERO
var _punch := Vector2.ZERO  # aim punch at its start: pitch, yaw (radians)
var _punch_t := 0.0
var _bob_roll: float = 0.0
var _fov_push: float = 0.0
var _shown_weapon: String = ""
var _reload_step: String = "" # the stage of the reload and the rounds in, as the hands were last told
var _last_blind: float = 0.0
var _placed := Vector3.INF

func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = MoveSim.PLAYER_RADIUS
	cap.height = MoveSim.PLAYER_HEIGHT
	col.shape = cap
	col.position = Vector3(0, MoveSim.PLAYER_HEIGHT * 0.5, 0)
	add_child(col)

	head = Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, MoveSim.EYE_HEIGHT, 0)
	add_child(head)

	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.fov = GameConfig.base_fov
	camera.near = 0.08
	camera.far = 420.0
	camera.cull_mask = 1 # the world; the weapon is drawn on top from its own camera
	head.add_child(camera)
	add_child(_arc)

	# The first-person weapon has its own layer, camera and light so it never pokes into a wall
	vm_canvas = CanvasLayer.new()
	vm_canvas.layer = 1
	vm_canvas.visible = false
	add_child(vm_canvas)
	var vpc := SubViewportContainer.new()
	vpc.set_anchors_preset(Control.PRESET_FULL_RECT)
	vpc.stretch = true
	vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vm_canvas.add_child(vpc)
	vm_viewport = SubViewport.new()
	vm_viewport.transparent_bg = true
	vm_viewport.handle_input_locally = false
	_sync_vm_msaa()
	GameConfig.settings_changed.connect(_sync_vm_msaa)
	vm_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vpc.add_child(vm_viewport)
	vm_camera = Camera3D.new()
	vm_camera.fov = 68.0
	vm_camera.near = 0.01
	vm_camera.far = 8.0
	vm_camera.cull_mask = 2 # Viewmodel only (Layer 2)
	vm_camera.environment = Atmosphere.viewmodel_environment()
	vm_viewport.add_child(vm_camera)
	var vm_sun := DirectionalLight3D.new()
	vm_sun.layers = 2
	vm_sun.light_color = Color(1.0, 0.87, 0.72)
	vm_sun.light_energy = 1.10
	vm_sun.rotation_degrees = Vector3(-34, -40, 0)
	vm_viewport.add_child(vm_sun)
	var vm_fill := DirectionalLight3D.new()
	vm_fill.layers = 2
	vm_fill.light_color = Color(0.58, 0.70, 0.84)
	vm_fill.light_energy = 0.48
	vm_fill.rotation_degrees = Vector3(28, 135, 0)
	vm_viewport.add_child(vm_fill)
	Atmosphere.viewmodel_lights(vm_sun, vm_fill) # lit by sun or shade, wherever the player stands
	viewmodel = ViewmodelRig.new()
	vm_camera.add_child(viewmodel)

	MatchManager.local_input_provider = _sample_input
	MatchManager.spawned.connect(_on_spawned)
	MatchManager.shot_fired.connect(_on_shot_fired)
	MatchManager.playback_ended.connect(_on_playback_ended)
	MatchManager.throw_started.connect(_on_throw_started)
	MatchManager.heavy_started.connect(_on_heavy_started)
	MatchManager.playback_event.connect(func(sig: String, args: Array) -> void:
		if sig == "throw_started" or sig == "heavy_started": callv("_on_" + sig, args + [true]))
	MatchManager.chain_kept.connect(func(id: String, kind: String, spd: float) -> void:
		if id == MatchManager.local_id:
			chain_kept.emit(kind, spd))
	MatchManager.player_hit.connect(_on_player_hit)
	MatchManager.hit_confirmed.connect(_on_hit_confirmed)
	MatchManager.explosion.connect(_on_explosion)
	MatchManager.grenade_thrown.connect(_on_grenade_thrown)
	MatchManager.player_jumped.connect(func(id: String) -> void:
		if id == MatchManager.local_id: jumped.emit())
	MatchManager.player_landed.connect(func(id: String, impact: float) -> void:
		if id == MatchManager.local_id:
			landed.emit(impact)
			if impact > 6.5:
				GameConfig.rumble(0.2, 0.4, 0.08))

func _sync_vm_msaa() -> void:
	if vm_viewport == null:
		return
	match GameConfig.graphics_quality:
		"low": vm_viewport.msaa_3d = Viewport.MSAA_DISABLED
		"ultra": vm_viewport.msaa_3d = Viewport.MSAA_4X
		_: vm_viewport.msaa_3d = Viewport.MSAA_2X

func _me() -> Dictionary:
	return MatchManager.combatants.get(MatchManager.local_id, {})

func set_viewmodel_active(active_flag: bool) -> void:
	if vm_canvas != null:
		vm_canvas.visible = active_flag

## Kept from the first build, for the screenshot tools: the match normally places the player itself.
func spawn_at(pos: Vector3, look_yaw: float, weapon_id: String) -> void:
	MatchManager.place(MatchManager.local_id, pos)
	MatchManager.give_weapon(MatchManager.local_id, weapon_id)
	_on_spawned(MatchManager.local_id)
	yaw = look_yaw

func set_primary_weapon(weapon_id: String) -> void:
	primary_weapon = weapon_id
	MatchManager.give_weapon(MatchManager.local_id, weapon_id)

## Draw the first-person weapon again (its finish changed).
func refresh_weapon_view() -> void:
	_shown_weapon = ""

func get_active_weapon_id() -> String:
	return MatchManager.get_active_weapon({"active_slot": active_slot, "primary_weapon": primary_weapon, "secondary_weapon": secondary_weapon, "melee": melee_weapon})

## Dead: first down where you were hit, then the whole kill through the killer's eyes (MatchManager's recording),
## then a living team-mate's eyes or, outside Search and Destroy, the respawn.
func start_killcam(killer_pos: Vector3) -> void:
	in_killcam = true
	spectating_id = ""
	_dead_t = 0.0
	_killcam_asked = false
	_dead_eye = head.global_position
	var at: Vector3 = _me().get("pos", global_position)
	_dead_floor = maxf(MatchManager.map.floor_below(at + Vector3(0, 0.3, 0)), at.y - 30.0)
	# The head goes over to the side away from the shot
	_dead_look = Vector3(pitch, yaw, 1.0 if (killer_pos - at).dot(Basis(Vector3.UP, yaw).x) > 0.0 else -1.0)
	_vm_hidden_by_death = true
	viewmodel.visible = false
	set_viewmodel_active(false)

## No coming back this round (Search and Destroy) or at all (out of lives in one in the chamber): watch the others
func _watches_when_dead() -> bool:
	return MatchManager.mode == "snd" or (MatchManager.mode == "oitc" and int(_me().get("lives", 0)) <= 0)

func _on_playback_ended(kind: String) -> void:
	_shown_weapon = ""
	if kind == "killcam" and not _me().get("alive", true):
		_leave_death()

func _leave_death() -> void:
	in_killcam = false
	_killcam_asked = true
	if _watches_when_dead():
		MatchManager.killcam_cancelled.emit()
		_spectate_next()
	else:
		MatchManager.skip_local_killcam()

## Through someone's eyes, in first person: their view, their weapon in the hands, their sights. The head moves as
## it does in play (steps, landings, the kick of a shot, a crouch that takes its time), whoever is being watched.
## False if there is nobody to look through.
func _draw_watch(id: String, delta: float) -> bool:
	var o: Dictionary = MatchManager.shown(id)
	if o.is_empty():
		return false
	MatchManager.watched_id = id
	var playing: bool = MatchManager.playback["active"]
	if playing and not o["alive"]:
		# The killer fell too before the recording ends: the view stays where the eyes were, the hands are gone
		_vm_hidden_by_death = true
		viewmodel.visible = false
		set_viewmodel_active(false)
		return true
	if playing:
		delta *= float(MatchManager.playback["speed"]) # a slowed replay slows the hands and the head with it
	primary_weapon = o["primary_weapon"]
	secondary_weapon = o["secondary_weapon"]
	melee_weapon = str(o.get("melee", "knife"))
	active_slot = o["active_slot"]
	var aim: float = o["ads_progress"]
	if playing:
		# The bolt takes the scope off the eye at once, before anyone has seen what the shot did: a replay of a kill
		# stays on the sight until the body has gone down
		if float(MatchManager.playback["t"]) > float(MatchManager.playback["hit_t"]) + 0.7:
			_watch_sight = move_toward(_watch_sight, 0.0, delta * 5.0)
		aim = maxf(aim, _watch_sight)
	is_crouching = o["crouching"]
	is_sliding = o["move_state"] == "sliding"
	is_wallrunning = str(o["move_state"]).begins_with("wallrun")
	wallrun_side = 1.0 if o["move_state"] == "wallrun_right" else (-1.0 if o["move_state"] == "wallrun_left" else 0.0)
	is_boosting = o["thrusting"]
	var vel: Vector3 = o["vel"]
	var hspd := Vector2(vel.x, vel.z).length()
	var on_floor: bool = o["move_state"] == "grounded" or is_sliding
	var eye := MoveSim.eye_for(is_crouching, is_sliding)
	var pos := MatchManager.get_view_pos(id)
	var opened := _watch_key != id + str(MatchManager.playback["kind"] if playing else "")
	if opened:
		# A new pair of eyes: everything starts where it is, nothing swings over from the last one
		_watch_key = id + str(MatchManager.playback["kind"] if playing else "")
		_shown_weapon = ""
		_reload_step = PlayerController._reload_step_of(o)
		_eye_h = eye
		_smooth_y = pos.y
		_bob_amount = 0.0
		_kick_pitch = 0.0
		_kick_yaw = 0.0
		_kick_want_pitch = 0.0
		_kick_want_yaw = 0.0
		_roll.snap(Vector3.ZERO)
		_last_yaw = o["yaw"]
		ads_progress = aim
		_watch_land = Vector2(0.0, 9.0)
		_watch_fall = 0.0
		_watch_sight = 0.0
	ads_progress = _ease_aim(aim, id, delta)
	speed_fx = _over_sprint(hspd)
	# Landing: the match keeps no record of it, but the fall just before it says how hard it was
	if on_floor:
		if _watch_fall > Feel.LAND_MIN_IMPACT:
			_watch_land = Vector2(_watch_fall, 0.0)
		_watch_fall = 0.0
	else:
		_watch_fall = maxf(0.0, -vel.y)
	_watch_land.y += delta
	var land := _landing(_watch_land.x, _watch_land.y)
	_smooth_y = lerpf(_smooth_y, pos.y, 1.0 - exp(-20.0 * delta)) if on_floor and absf(pos.y - _smooth_y) < 0.7 else pos.y
	_eye_h = lerpf(_eye_h, eye, 1.0 - exp(-16.0 * delta))
	var bob := _walk_bob(hspd, on_floor and not is_sliding and hspd > 0.8, delta)
	_settle_kick(delta)
	var sway := MatchManager.sway_of(o)
	var oyaw: float = o.get("view_yaw", o["yaw"]) if not MatchManager.authority and not playing else o["yaw"]
	var opitch: float = o.get("view_pitch", o["pitch"]) if not MatchManager.authority and not playing else o["pitch"]
	# The head carries the look, as in play: the weapon view puts its recoil knock on the camera itself
	var look := Basis.from_euler(Vector3(opitch + sway.y + _kick_pitch + land.y, oyaw + sway.x + _kick_yaw, _lean(vel, oyaw, on_floor, delta) + _bob_roll))
	head.global_transform = Transform3D(look, Vector3(pos.x, _smooth_y + _eye_h + bob.y + land.x, pos.z) + Basis(Vector3.UP, oyaw).x * bob.x)
	camera.transform = Transform3D.IDENTITY
	var spec := WeaponDB.get_spec(get_active_weapon_id())
	camera.fov = lerpf(GameConfig.base_fov, float(spec["ads_fov"]), smoothstep(0.0, 1.0, ads_progress))
	viewmodel.visible = true
	set_viewmodel_active(true)
	_drive_viewmodel(o, spec, delta, hspd, on_floor, opened)
	return true

## Head bob: the eye drops on every footfall and sways from foot to foot. One stride per step, the same stride
## the sound of the feet uses, so a sprint is heavier and longer-legged, not just faster. Gone when aimed or in the air,
## and under "reduce motion" (the feet are still heard).
func _walk_bob(hspd: float, walking: bool, delta: float) -> Vector2:
	var gait := clampf((hspd - MoveSim.WALK_SPEED) / (MoveSim.SPRINT_SPEED - MoveSim.WALK_SPEED), 0.0, 1.0)
	var want_bob := lerpf(Feel.BOB_WALK, Feel.BOB_SPRINT, gait) * clampf(hspd / MoveSim.WALK_SPEED, 0.0, 1.0) if walking else 0.0
	_bob_amount = 0.0 if GameConfig.reduce_motion else lerpf(_bob_amount, want_bob * (1.0 - ads_progress * 0.85), 1.0 - exp(-Feel.BOB_FADE * delta))
	if walking:
		var before := _bob_phase
		_bob_phase += hspd * delta / Feel.stride(hspd, is_crouching, false) * PI
		if floorf(_bob_phase / PI) != floorf(before / PI) and MatchManager.watched_id == "":
			stepped.emit(int(floorf(_bob_phase / PI)) % 2 == 0)
	var at := Feel.bob(_bob_phase, _bob_amount)
	_bob_roll = at.z
	return Vector2(at.x, at.y)

## Landing: the knees take it. Down fast, back up slower, deeper for a harder landing, and the view nods.
## Returns how far the eye drops (metres) and how far the view nods (radians).
static func _landing(impact: float, age: float) -> Vector2:
	if GameConfig.reduce_motion or impact <= Feel.LAND_MIN_IMPACT:
		return Vector2.ZERO
	var over := impact - Feel.LAND_MIN_IMPACT
	return Vector2(-minf(Feel.LAND_DIP_MAX, over * Feel.LAND_DIP_PER_MS) * Feel.land_bend(age),
		-deg_to_rad(minf(Feel.LAND_NOD_MAX_DEG, over * Feel.LAND_NOD_DEG)) * Feel.land_bend(age - Feel.LAND_NOD_LATE))

## The lean of the head, in radians: into a strafe, away from the wall on a wall-run, a little in a slide, and into turns
## taken at speed. None under "reduce motion".
func _lean(vel: Vector3, look_yaw: float, on_floor: bool, delta: float) -> float:
	var turn_rate := angle_difference(_last_yaw, look_yaw) / maxf(delta, 0.0001)
	_last_yaw = look_yaw
	if GameConfig.reduce_motion:
		_roll.snap(Vector3.ZERO)
		return 0.0
	var want := Feel.WALLRUN_ROLL_DEG * wallrun_side + (Feel.SLIDE_ROLL_DEG if is_sliding else 0.0)
	if on_floor and not is_sliding:
		var sideways := vel.x * cos(look_yaw) - vel.z * sin(look_yaw)
		want -= Feel.STRAFE_ROLL_DEG * clampf(sideways / MoveSim.WALK_SPEED, -1.0, 1.0) * (1.0 - ads_progress * 0.7)
	want += Feel.TURN_ROLL_DEG * clampf(turn_rate / Feel.TURN_ROLL_RATE, -1.0, 1.0) * clampf(Vector2(vel.x, vel.z).length() / MoveSim.SPRINT_SPEED - 0.6, 0.0, 1.0)
	return _roll.step(Vector3(deg_to_rad(want), 0.0, 0.0), delta).x

## Something throws the head about: degrees it tips (x) and nods (y) by before the neck brings it back. Never under "reduce motion".
func _throw_head(deg: Vector3) -> void:
	if not GameConfig.reduce_motion:
		_roll.kick(deg * (PI / 180.0) * TAU * Feel.ROLL_FREQ * 2.0)

## The match moves the aim clock 60 times a second; the eye, the zoom and the sights go along with it at any frame rate:
## at the clock's own speed, and faster where it has jumped (another weapon in the hands).
func _ease_aim(clock: float, id: String, delta: float) -> float:
	var sec := float(MatchManager.spec_of(id, get_active_weapon_id())["ads_time"]) * (1.0 if clock > ads_progress else 0.5)
	return move_toward(ads_progress, clock, delta * maxf(1.0 / sec, absf(clock - ads_progress) / (2.0 * MatchManager.TICK)))

## How far above a sprint this is: 0 at sprint speed, 1 at the speed cap.
static func _over_sprint(hspd: float) -> float:
	return clampf((hspd - MoveSim.SPRINT_SPEED) / (MoveSim.MAX_EXO_HORIZ_SPEED - MoveSim.SPRINT_SPEED), 0.0, 1.0)

## Recoil: the view snaps up to where the shot threw it, then settles back.
func _kick_view(weapon_id: String, charge: float = 0.0) -> void:
	var spec := WeaponDB.shot_spec(weapon_id, charge)
	var kick := Feel.RECOIL_VIEW * (Feel.RECOIL_AIMED if ads_progress > 0.8 else 1.0) * float(MatchManager.spec_of(combatant_id, weapon_id).get("recoil_mult", 1.0))
	_kick_want_pitch += float(spec.get("recoil_pitch", 0.05)) * kick
	_kick_want_yaw += float(spec.get("recoil_yaw", 0.01)) * kick * (1.0 if randf() < 0.5 else -1.0)

func _settle_kick(delta: float) -> void:
	_kick_pitch = lerpf(_kick_pitch, _kick_want_pitch, 1.0 - exp(-Feel.RECOIL_SNAP * delta))
	_kick_yaw = lerpf(_kick_yaw, _kick_want_yaw, 1.0 - exp(-Feel.RECOIL_SNAP * delta))
	_kick_want_pitch = lerpf(_kick_want_pitch, 0.0, 1.0 - exp(-Feel.RECOIL_RECOVER * delta))
	_kick_want_yaw = lerpf(_kick_want_yaw, 0.0, 1.0 - exp(-Feel.RECOIL_RECOVER * delta))

func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)

func _on_spawned(id: String) -> void:
	if id != MatchManager.local_id:
		return
	combatant_id = id
	var c := _me()
	if c.is_empty():
		return
	yaw = c["yaw"]
	pitch = 0.0
	in_killcam = false
	_killcam_asked = false
	spectating_id = ""
	if MatchManager.playback["active"] and MatchManager.playback["kind"] == "killcam":
		MatchManager.stop_playback()
	_kick_pitch = 0.0
	_kick_yaw = 0.0
	_kick_want_pitch = 0.0
	_kick_want_yaw = 0.0
	_flinch = Vector3.ZERO
	_punch_t = 0.0
	_trauma = 0.0
	_smooth_y = c["pos"].y
	_shown_weapon = ""
	_nade_shown = ""
	if viewmodel != null and viewmodel.has_method("set_bomb_work"):
		viewmodel.set_bomb_work(false)
	_ensure_avatar(c)
	if avatar != null and avatar.has_method("respawn"):
		avatar.respawn()
	_vm_hidden_by_death = not visible
	viewmodel.visible = true
	set_viewmodel_active(visible)

func _ensure_avatar(c: Dictionary) -> void:
	if avatar != null or not ResourceLoader.exists(AVATAR_PATH):
		return
	avatar = load(AVATAR_PATH).create(self, combatant_id, str(c.get("skin", "")), str(c["team"]), true)
	_avatar_state = load(AVATAR_STATE_PATH).new()
	_hit_areas = HitShapes.find_hit_areas(self)

# ---------------------------------------------------------------------------------------------
# Keys
# ---------------------------------------------------------------------------------------------

## Walking keys do not skip a killcam: hands still on them from the fight cut it short.
static func _is_step_key(event: InputEvent) -> bool:
	return ["move_forward", "move_back", "move_left", "move_right", "sprint", "crouch"].any(func(a: String) -> bool: return event.is_action(a))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		GameConfig.using_controller = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.25:
		GameConfig.using_controller = true
	elif event is InputEventKey and event.pressed:
		GameConfig.using_controller = false
	elif event is InputEventMouseButton and event.pressed:
		GameConfig.using_controller = false
	elif event is InputEventMouseMotion and event.relative.length() > 2.0:
		GameConfig.using_controller = false
	if not MatchManager.active:
		return
	var c := _me()
	if c.is_empty():
		return
	if not c["alive"]:
		var is_joy_btn: bool = event is InputEventJoypadButton and event.pressed
		if event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton or is_joy_btn) and not event.is_echo() and not _is_step_key(event):
			var pb: Dictionary = MatchManager.playback
			if pb["active"]:
				if pb["kind"] == "killcam":
					MatchManager.stop_playback() # skipped: on to the team-mate or the respawn
			elif in_killcam and _dead_t < DEATH_KEYS_SEC:
				pass
			elif in_killcam:
				_leave_death()
			elif not _watches_when_dead():
				MatchManager.skip_local_killcam()
			else:
				# Any key/button: the next player. Right mouse button / LB: the one before
				var prev: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT) or (is_joy_btn and (event as InputEventJoypadButton).button_index == JOY_BUTTON_LEFT_SHOULDER)
				_spectate_next(-1 if prev else 1)
		return
	if MatchManager.playback["active"]:
		if MatchManager.playback["kind"] == "killcam":
			MatchManager.stop_playback() # already alive again: never trap a live player inside a personal killcam
		else:
			return # the final killcam: nobody plays, nobody skips
	if input_locked or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var sens := GameConfig.mouse_sensitivity
		if ads_progress > 0.25:
			sens *= lerpf(1.0, GameConfig.ads_sensitivity_mult, ads_progress)
		yaw = wrapf(yaw - event.relative.x * sens, -PI, PI)
		pitch = clampf(pitch - event.relative.y * sens, deg_to_rad(-85.0), deg_to_rad(85.0))
		viewmodel.add_look_sway(event.relative)
	elif event.is_action_pressed("jump"): _jump_p = true
	elif event.is_action_pressed("crouch"): _crouch_p = true
	elif event.is_action_pressed("fire"): _fire_p = true
	elif event.is_action_pressed("reload"): _reload_p = true
	elif event.is_action_pressed("weapon_primary"): _slot = "primary"
	elif event.is_action_pressed("weapon_secondary"): _slot = "secondary"
	elif event.is_action_pressed("weapon_melee"): _slot = "melee"
	elif event.is_action_pressed("quick_switch"): _slot = "last"
	elif event.is_action_pressed("inspect"): _inspect_p = true
	elif event.is_action_pressed("grenade_frag"): _throw = "molly" # the action keeps its old name in project.godot
	elif event.is_action_pressed("grenade_flash"): _throw = "flash"
	elif event.is_action_pressed("grenade_smoke"): _throw = "smoke"
	elif event.is_action_pressed("streak_use"): _streak = true
	elif event.is_action_pressed("drop_bomb"): _drop_bomb_p = true

## Called by the match once per simulation tick: what the player is pressing right now.
func _sample_input() -> MoveInput:
	var inp := MoveInput.new()
	var punch := aim_punch()
	inp.yaw = yaw + punch.y
	inp.pitch = pitch + punch.x
	if input_override.is_valid():
		var o: MoveInput = input_override.call()
		if o != null:
			yaw = o.yaw
			pitch = o.pitch
			return o
		return inp
	var live := not input_locked and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_menu_click = Input.is_action_pressed("fire") and (_menu_click or not live) # (the shop closes by itself as a round goes live)
	if live:
		var v := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
		inp.right = v.x
		inp.forward = v.y
		inp.jump = Input.is_action_pressed("jump")
		inp.crouch = Input.is_action_pressed("crouch")
		inp.sprint = Input.is_action_pressed("sprint")
		inp.fire = Input.is_action_pressed("fire") and not _menu_click
		inp.ads = Input.is_action_pressed("ads")
		inp.interact = Input.is_action_pressed("interact")
		inp.drop_bomb = _drop_bomb_p
		inp.jump_pressed = _jump_p
		inp.crouch_pressed = _crouch_p
		inp.fire_pressed = _fire_p
		inp.reload = _reload_p
		inp.select_slot = _slot
		inp.throw_grenade = _throw
		if _streak:
			inp.use_streak = MatchManager.activate_streak(MatchManager.local_id)
		_inspect(inp)
	_inspect_p = false
	_jump_p = false
	_crouch_p = false
	_fire_p = false
	_reload_p = false
	_slot = ""
	_throw = ""
	_streak = false
	_drop_bomb_p = false
	return inp

## True when these keys leave no room for an inspect: it must not start, and one that is running ends.
static func blocks_inspect(inp: MoveInput, reloading: bool) -> bool:
	return reloading or inp.ads or inp.fire or inp.fire_pressed or inp.reload or inp.select_slot != "" \
		or inp.throw_grenade != "" or inp.use_streak != "" or inp.interact

func _inspect(inp: MoveInput) -> void:
	var blocked := PlayerController.blocks_inspect(inp, bool(_me().get("reloading", false)))
	_inspect_t = maxf(0.0, _inspect_t - MoveSim.TICK)
	if inspecting and (blocked or _inspect_t <= 0.0):
		inspecting = false
		if blocked:
			if viewmodel.has_method("cancel_inspect"):
				viewmodel.cancel_inspect()
			inspect_cancelled.emit()
	elif _inspect_p and not blocked and not inspecting:
		inspecting = true
		_inspect_t = INSPECT_SEC
		viewmodel.trigger_inspect()
		inspect_started.emit()

# ---------------------------------------------------------------------------------------------
# What the match tells us
# ---------------------------------------------------------------------------------------------

## Is this for the hands on the screen? They are your own, or those of whoever is watched; in a killcam they do what the
## recording says (`again`), not what their owner is up to in the match meanwhile.
func _in_hand(id: String, again: bool) -> bool:
	return id == (MatchManager.watched_id if MatchManager.watched_id != "" else MatchManager.local_id) and again == MatchManager.playback["active"]

## The knife's arm goes back; what the blade meets comes with `shot_fired`, when it lands.
func _on_heavy_started(id: String, again: bool = false) -> void:
	if _in_hand(id, again):
		viewmodel.trigger_heavy_attack()
	if avatar != null and id == MatchManager.local_id and not again:
		avatar.melee(true)

func _on_shot_fired(shooter_id: String, weapon_id: String, _from: Vector3, _to: Vector3, _info: Dictionary) -> void:
	if _info.get("heavy", false):
		if _in_hand(shooter_id, _info.get("replay", false)):
			viewmodel.notify_melee(_info["hit_id"] != "", true, _info.get("behind", false))
		return
	if MatchManager.watched_id != "":
		# Looking through someone else's eyes: their weapon fires in the hands
		if _in_hand(shooter_id, _info.get("replay", false)):
			if _info.get("replay", false) and absf(float(MatchManager.playback["hit_t"]) - float(MatchManager.playback["t"])) < 0.5:
				_watch_sight = maxf(ads_progress, float(_info.get("ads", ads_progress)))
			viewmodel.trigger_shot(_info.get("charge", 0.0))
			if WeaponDB.get_spec(weapon_id).get("slot", "") == "melee" and viewmodel.has_method("notify_melee"):
				viewmodel.notify_melee(_info.get("hit_id", "") != "")
			_kick_view(weapon_id, _info.get("charge", 0.0))
		return
	if shooter_id != MatchManager.local_id or _info.get("replay", false):
		return
	viewmodel.trigger_shot(_info.get("charge", 0.0))
	var is_melee: bool = WeaponDB.get_spec(weapon_id).get("slot", "") == "melee"
	if is_melee and viewmodel.has_method("notify_melee"):
		viewmodel.notify_melee(_info.get("hit_id", "") != "")
	if is_melee:
		GameConfig.rumble(0.25, 0.2, 0.07)
	elif weapon_id in ["harrier", "peregrine", "brecha"]:
		GameConfig.rumble(0.45, 0.85, 0.14)
	else:
		GameConfig.rumble(0.3, 0.55, 0.10)
	_kick_view(weapon_id, _info.get("charge", 0.0)) # where the bullet went was decided before the kick
	add_trauma(0.12)
	if avatar != null and avatar.has_method("fire"):
		if WeaponDB.get_spec(weapon_id).get("slot", "") == "melee":
			avatar.melee()
		else:
			avatar.fire(_info.get("charge", 0.0))

## The aim punch right now (pitch, yaw in radians): in the view and in the aim the match gets.
func aim_punch() -> Vector2:
	var k := clampf(_punch_t / Feel.AIM_PUNCH_RECOVER_SEC, 0.0, 1.0)
	return _punch * k * k

func _on_player_hit(victim_id: String, attacker_id: String, amount: int, zone: String, _dir: Vector3, _killed: bool, _weapon: String) -> void:
	if victim_id != MatchManager.local_id:
		return
	var from: Vector3 = MatchManager.combatants.get(attacker_id, {}).get("pos", global_position)
	damage_taken.emit(from, amount)
	GameConfig.rumble(0.4, 0.7, 0.12)
	add_trauma(clampf(float(amount) / 120.0, 0.15, 0.7))
	# The view is knocked: up and to a side, harder for a harder hit
	var knock := deg_to_rad(minf(Feel.FLINCH_MAX_DEG, float(amount) * Feel.FLINCH_DEG_PER_HP))
	if not GameConfig.reduce_motion:
		_flinch += Vector3(0.0, 0.0, knock * randf_range(-0.5, 0.5)) # the head rolls; the aim itself is the punch below
	# Aim punch: an enemy's hit kicks the aim up and to a side, harder from a heavier gun
	var deg := Feel.aim_punch_deg(_weapon, amount, zone) if MatchManager.are_enemies(attacker_id, victim_id) else 0.0
	if deg > 0.0:
		var side := randf_range(-0.5, 0.5)
		_punch = aim_punch() + Vector2(deg_to_rad(deg), deg_to_rad(deg) * side)
		_punch_t = Feel.AIM_PUNCH_RECOVER_SEC
		if viewmodel != null and viewmodel.has_method("aim_punch"):
			viewmodel.aim_punch(deg, Vector2(-side, 1.0))

func _on_hit_confirmed(_target_id: String, _damage: int, killed: bool, style: Dictionary) -> void:
	hit_confirmed.emit(killed, bool(style.get("headshot", false)))
	GameConfig.rumble(0.55 if killed else 0.35, 0.35 if killed else 0.15, 0.09 if killed else 0.06)
	# A guest's own machine lets the blade pass and learns only here that it met somebody
	if not MatchManager.authority and style.get("melee", false) and active_slot == "melee" and MatchManager.watched_id == "":
		viewmodel.notify_melee(true, style.get("heavy", false), style.get("behind", false))

func _on_explosion(type: String, pos: Vector3, radius: float) -> void:
	if type == "smoke":
		return
	var d := pos.distance_to(global_position)
	if d < radius * 2.0:
		add_trauma((1.0 - d / (radius * 2.0)) * (1.0 if type == "bomb" else 0.6))

func _on_grenade_thrown(_gid: int, _type: String, _owner_id: String, _pos: Vector3) -> void:
	pass # the hand moved at throw_started; this is the moment the throwable is in the air

## The arm goes forward: out of the held pose if the throwable was in the hand, the whole move otherwise.
func _on_throw_started(id: String, type: String, again: bool = false) -> void:
	if not _in_hand(id, again):
		return
	if _nade_shown != "" and viewmodel.has_method("release_throw"):
		viewmodel.release_throw(false)
	elif viewmodel.has_method("trigger_throw"):
		viewmodel.trigger_throw(type, 0)
	_nade_shown = ""

func _spectate_next(step: int = 1) -> void:
	var c := _me()
	var mates: Array[String] = []
	for id: String in MatchManager.combatants.keys():
		var o: Dictionary = MatchManager.combatants[id]
		if o["alive"] and id != MatchManager.local_id and (o["team"] == c.get("team", "") or MatchManager.is_ffa()):
			mates.append(id)
	if mates.is_empty():
		spectating_id = ""
		return
	in_killcam = false
	spectating_id = mates[posmod(maxi(mates.find(spectating_id), 0 if step < 0 else -1) + step, mates.size())]

# ---------------------------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_arc.visible = false # shown again below while there is a throw to aim, and by nothing else
	if not MatchManager.active or not visible:
		return
	var c := _me()
	if c.is_empty():
		return
	MatchManager.watched_id = ""
	if avatar != null:
		avatar.visible = not MatchManager.playback["active"] # your own shadow belongs to the present
	if MatchManager.playback["active"]:
		if c["alive"] and MatchManager.playback["kind"] == "killcam":
			MatchManager.stop_playback()
		# A killcam has the screen
		elif _draw_watch(MatchManager.playback["watch_id"], delta):
			_emit_hud_state(c, null)
			return
	if not c["alive"]:
		_draw_dead(c, delta)
		_emit_hud_state(c, null)
		return
	var b: MoveBody = MatchManager.get_body(MatchManager.local_id)
	if b == null:
		return

	primary_weapon = c["primary_weapon"]
	secondary_weapon = c["secondary_weapon"]
	melee_weapon = str(c.get("melee", "knife"))
	active_slot = c["active_slot"]
	ads_progress = _ease_aim(c["ads_progress"], MatchManager.local_id, delta)
	if not input_locked and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not MatchManager.playback["active"]:
		_apply_controller_look(delta)
	is_crouching = c["crouching"]
	if (c["move_state"] == "sliding") != is_sliding:
		_throw_head(Vector3(-1.2, -0.8, 0.0) if not is_sliding else Vector3(0.9, 0.5, 0.0))
	is_sliding = c["move_state"] == "sliding"
	is_wallrunning = c["move_state"].begins_with("wallrun")
	var side := 1.0 if c["move_state"] == "wallrun_right" else (-1.0 if c["move_state"] == "wallrun_left" else 0.0)
	if side != wallrun_side: # the first foot throws the head over, the last one throws it back
		_throw_head(Vector3(Feel.WALLRUN_ROLL_DEG * 0.22 * (side if side != 0.0 else -wallrun_side), -0.9 if side != 0.0 else 0.7, 0.0))
	wallrun_side = side
	if c["thrusting"] and not is_boosting:
		GameConfig.rumble(0.35, 0.12, 0.09) # the valve, felt once in the hands; the weapon and the lens do the rest
		_throw_head(Vector3(0.0, -0.7, 0.0))
	elif is_boosting and not c["thrusting"] and not b.on_ground():
		_throw_head(Vector3(0.0, 0.4, 0.0))
	is_boosting = c["thrusting"]
	var on_floor := b.on_ground()
	var hspd := b.speed_xz()

	# Moved from outside (a screenshot tool set global_position): the simulation follows
	if _placed != Vector3.INF and global_position.distance_squared_to(_placed) > 1e-4:
		MatchManager.place(MatchManager.local_id, global_position)
		_smooth_y = global_position.y
	# Feet: where the simulation says, eased between its ticks; a stair is a ramp to the eye, not a jolt
	var p: Vector3 = MatchManager.get_view_pos(MatchManager.local_id)
	if on_floor and absf(p.y - _smooth_y) < 0.7:
		_smooth_y = lerpf(_smooth_y, p.y, 1.0 - exp(-20.0 * delta))
	else:
		_smooth_y = p.y
	global_position = Vector3(p.x, _smooth_y, p.z)
	_placed = global_position
	rotation = Vector3.ZERO

	speed = hspd
	grounded = on_floor
	_watch_key = ""
	var bob := _walk_bob(hspd, on_floor and not is_sliding and hspd > 0.8, delta)
	var land := _landing(b.land_impact, b.land_age + (MatchManager.tick_fraction() - 1.0) * MatchManager.TICK) # (eased between ticks, like the feet)
	_eye_h = lerpf(_eye_h, MoveSim.eye_height(b), 1.0 - exp(-16.0 * delta))
	head.position = Vector3(bob.x, _eye_h + bob.y + land.x, 0.0)

	speed_fx = _over_sprint(hspd)
	_trauma = maxf(0.0, _trauma - delta * 2.4)
	var shake := 0.0 if GameConfig.reduce_motion else _trauma * _trauma * 0.03
	_settle_kick(delta)
	_flinch = _flinch.lerp(Vector3.ZERO, 1.0 - exp(-Feel.FLINCH_RECOVER * delta))
	_punch_t = maxf(0.0, _punch_t - delta)
	var punch := aim_punch()
	# A long-held scope sways: the whole view does, so the reticle stays where the shot will go
	var sway := MatchManager.sway_of(c)
	var tip := _lean(Vector3(b.vx, b.vy, b.vz), yaw, on_floor, delta)
	var nod := _roll.value.y * (1.0 - ads_progress)
	head.rotation = Vector3(pitch + punch.x + sway.y + _kick_pitch + land.y + nod + _flinch.x + randf_range(-shake, shake), yaw + punch.y + sway.x + _kick_yaw + _flinch.y,
		tip + _bob_roll + _flinch.z + randf_range(-shake, shake))
	camera.transform = Transform3D.IDENTITY

	# Field of view opens with speed: sprint, slide, wall-run, thruster
	var spec := WeaponDB.get_spec(get_active_weapon_id())
	var push := 0.0
	if is_sliding: push = Feel.FOV_SLIDE
	elif is_wallrunning: push = Feel.FOV_WALLRUN
	elif is_boosting: push = Feel.FOV_THRUST
	elif hspd > 6.4 and on_floor: push = Feel.FOV_SPRINT
	push = maxf(push, Feel.FOV_SPRINT + Feel.FOV_MOMENTUM * speed_fx) if speed_fx > 0.0 else push
	if GameConfig.reduce_motion:
		push = 0.0
	# (it opens with a rush and closes at leisure)
	_fov_push = lerpf(_fov_push, push, 1.0 - exp(-Feel.FOV_SPEED * (1.5 if push > _fov_push else 0.9) * delta))
	camera.fov = lerpf(GameConfig.base_fov + _fov_push, float(spec["ads_fov"]), smoothstep(0.0, 1.0, ads_progress))

	if _vm_hidden_by_death:
		_vm_hidden_by_death = false
		viewmodel.visible = true
		set_viewmodel_active(true)
	_drive_viewmodel(c, spec, delta, hspd, on_floor)
	_drive_avatar(c, b)
	if c["nade"] != "" and not MatchManager.playback["active"] and not MatchManager._nobody_plays():
		_arc.show_flight(MatchManager.predict_throw(MatchManager.local_id, c["nade"], yaw + punch.y, pitch + punch.x, global_position),
			c["nade"], camera.global_transform, delta)
	_emit_hud_state(c, b)

func _drive_viewmodel(c: Dictionary, spec: Dictionary, delta: float, hspd: float, on_floor: bool, quiet: bool = false) -> void:
	# A picked throwable sits in the hand until the left click throws it
	var nade: String = c.get("nade", "")
	if nade != _nade_shown:
		if nade != "" and viewmodel.has_method("hold_throw"):
			viewmodel.hold_throw(nade)
		elif nade == "" and viewmodel.has_method("cancel_throw"):
			viewmodel.cancel_throw() # put away (a throw clears _nade_shown before this is reached)
		_nade_shown = nade
	var wid := get_active_weapon_id()
	# The arms are the operator's own, the metal the owner's (looking through another's eyes)
	var worn: String = str(c["finishes"].get(wid, "carbon")) if MatchManager.watched_id != "" else ""
	var shown_key := wid + "/" + str(c["team"]) + "/" + str(c["skin"]) + "/" + worn
	if shown_key != _shown_weapon:
		_shown_weapon = shown_key
		if viewmodel.has_method("set_operator"):
			viewmodel.set_operator(c["team"], str(c["skin"]))
		viewmodel.finish = worn
		viewmodel.equip_weapon(wid, quiet) # quiet: it was in the hands already, no draw
	# A reload: a magazine is one move, rounds that go in one by one are one for each ("" = stopped before its end)
	var step := PlayerController._reload_step_of(c)
	if nade != "":
		_reload_step = ""
	elif step != _reload_step:
		var stage: String = c["reload_stage"]
		if stage != "" and viewmodel.has_method("reload_stage"):
			viewmodel.reload_stage(stage, float(spec["reload_start" if stage == "port" else "reload_" + stage]))
		elif step != "" and _reload_step == "":
			viewmodel.trigger_reload(float(spec["reload_time"]))
		elif step == "" and viewmodel.has_method("reload_stage") and not (_reload_step.begins_with(" ") or _reload_step.begins_with("end")):
			viewmodel.reload_stage("", 0.0)
		_reload_step = step
	if "charge" in viewmodel:
		viewmodel.charge = c["charge"]
	if "thermal_charge" in viewmodel:
		viewmodel.thermal_charge = float(c.get("thermal", 0.0))
	if "throw_wind" in viewmodel:
		viewmodel.throw_wind = float(c.get("nade_wind", 0.0))
	if "melee_weapon_id" in viewmodel:
		viewmodel.melee_weapon_id = melee_weapon
	if viewmodel.has_method("set_bomb_work"):
		var work: float = maxf(c["planting"], c["defusing"])
		viewmodel.set_bomb_work(work > 0.0, work, c["defusing"] > 0.0)
	if "game_sprinting" in viewmodel:
		viewmodel.game_sprinting = 1 if c["sprinting"] else 0
	if "mantling" in viewmodel:
		viewmodel.mantling = c["mantling"]
	viewmodel.game_vel = (c["vel"] as Vector3).rotated(Vector3.UP, -float(c["yaw"]))
	viewmodel.game_crouching = c["crouching"]
	viewmodel.update_viewmodel(delta, ads_progress, hspd, on_floor, wallrun_side, is_sliding, is_boosting)

## Right-stick look vector (radians: yaw delta in x, pitch delta in y) with radial deadzone and nonlinear curve.
static func stick_look(raw: Vector2, deadzone: float, sens: float, ads: float, ads_mult: float, invert_y: bool, delta: float) -> Vector2:
	var mag := raw.length()
	if mag <= deadzone:
		return Vector2.ZERO
	var dir := raw / mag
	var t := clampf((mag - deadzone) / maxf(1.0 - deadzone, 0.01), 0.0, 1.0)
	var curved := t * (0.25 + 0.75 * pow(t, 1.2))
	var scale := curved * sens * lerpf(1.0, ads_mult, ads) * delta
	return Vector2(-dir.x * scale, (dir.y if invert_y else -dir.y) * scale)

func _apply_controller_look(delta: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	var pad := pads[0]
	var raw := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
	var look := PlayerController.stick_look(raw, GameConfig.controller_deadzone, GameConfig.controller_sensitivity, ads_progress, GameConfig.controller_ads_mult, GameConfig.controller_invert_y, delta)
	if look != Vector2.ZERO:
		GameConfig.using_controller = true
		yaw = wrapf(yaw + look.x, -PI, PI)
		pitch = clampf(pitch + look.y, deg_to_rad(-85.0), deg_to_rad(85.0))
		viewmodel.add_look_sway(Vector2(-look.x * 220.0, -look.y * 220.0))

static func _reload_step_of(c: Dictionary) -> String:
	return "%s %d" % [c["reload_stage"], c["ammo"]] if c["reloading"] else ""

func _drive_avatar(c: Dictionary, b: MoveBody) -> void:
	if avatar == null:
		return
	PlayerController.fill_avatar_state(_avatar_state, c, b.on_ground(), yaw, pitch)
	avatar.apply(_avatar_state)
	if MatchManager.authority and not _hit_areas.is_empty():
		MatchManager.set_hit_shapes(combatant_id, HitShapes.from_areas(_hit_areas))

## Fills the characters' AvatarState from a player's entry. Shared with the actor that draws other players.
static func fill_avatar_state(s: RefCounted, c: Dictionary, on_floor: bool, aim_yaw: float, aim_pitch: float) -> void:
	s.set("velocity", c["vel"])
	s.set("aim_yaw", aim_yaw)
	s.set("aim_pitch", aim_pitch)
	s.set("stance", 1 if c["crouching"] else 0)
	s.set("on_floor", on_floor)
	s.set("sprinting", c["sprinting"])
	s.set("sliding", c["move_state"] == "sliding")
	s.set("wall_run", 1 if c["move_state"] == "wallrun_right" else (-1 if c["move_state"] == "wallrun_left" else 0))
	s.set("thrusting", c["thrusting"])
	s.set("mantling", c["mantling"])
	var wid := MatchManager.get_active_weapon(c)
	s.set("weapon_id", wid)
	s.set("weapon_finish", c["finishes"].get(wid, ""))
	s.set("finishes", c["finishes"])
	s.set("primary_id", c["primary_weapon"])
	s.set("secondary_id", c["secondary_weapon"])
	s.set("rounds", c["ammo"])
	s.set("reload_stage", c["reload_stage"])
	s.set("charge", c["charge"])
	s.set("nade", c["nade"])
	s.set("ads", c["ads_progress"])
	s.set("reloading", c["reloading"])
	s.set("planting", float(c["planting"]) > 0.0)
	s.set("defusing", float(c["defusing"]) > 0.0)
	s.set("carrying_bomb", c["has_bomb"])
	s.set("alive", c["alive"])

## Dead: down on the floor, your killcam, then a living team-mate's eyes (any key for the next one). With nobody left to
## look through, or while a respawn is on its way, you lie where you fell.
func _draw_dead(c: Dictionary, delta: float) -> void:
	_vm_hidden_by_death = true
	set_viewmodel_active(false)
	if avatar != null:
		PlayerController.fill_avatar_state(_avatar_state, c, true, yaw, 0.0)
		avatar.apply(_avatar_state)
	camera.fov = lerpf(camera.fov, GameConfig.base_fov, minf(1.0, delta * 6.0))
	_dead_t += delta
	if in_killcam and not _killcam_asked and _dead_t >= MatchManager.KILLCAM_WAIT_SEC:
		_killcam_asked = true
		if MatchManager.start_killcam():
			return
	if in_killcam and _dead_t >= DEATH_VIEW_SEC:
		_leave_death()
	if not in_killcam and _watches_when_dead():
		if not MatchManager.combatants.get(spectating_id, {}).get("alive", false):
			_spectate_next()
		if spectating_id != "" and _draw_watch(spectating_id, delta):
			return
	# The knees give way: the eyes fall as far as there is floor under them, and the head goes over on its side
	var y := maxf(_dead_floor + DEATH_EYE_M, _dead_eye.y - 4.9 * _dead_t * _dead_t)
	var down := smoothstep(0.0, 1.0, clampf((_dead_eye.y - y) / maxf(0.1, _dead_eye.y - _dead_floor - DEATH_EYE_M), 0.0, 1.0))
	head.global_transform = Transform3D(Basis.from_euler(Vector3(lerpf(_dead_look.x, 0.12, down), _dead_look.y, _dead_look.z * 1.1 * down)),
		Vector3(_dead_eye.x, y, _dead_eye.z))
	camera.transform = Transform3D.IDENTITY

func _site_here() -> String:
	return str(MatchManager.map.site_at(global_position).get("id", "")) if MatchManager.map != null else ""

func _emit_hud_state(c: Dictionary, b: MoveBody) -> void:
	var wid := get_active_weapon_id()
	var spec := WeaponDB.get_spec(wid)
	var snd: bool = not MatchManager.is_ffa()
	var bomb: Dictionary = MatchManager.bomb
	var blind: float = c["flash_blind"]
	# v: the player whose weapon and sights the HUD shows (the watched one while looking through their eyes)
	var v: Dictionary = MatchManager.shown(MatchManager.watched_id) if MatchManager.watched_id != "" else {}
	if v.is_empty():
		v = c
	var watch_kind := ""
	if MatchManager.watched_id != "":
		watch_kind = str(MatchManager.playback["kind"]) if MatchManager.playback["active"] else "spectate"
	var pickup := MatchManager.nearest_pickup(MatchManager.local_id) if (c["alive"] and not MatchManager.playback["active"]) else {}
	var pickup_name: String = str(WeaponDB.WEAPONS.get(str(pickup.get("weapon_id", "")), {}).get("name", ""))
	hud_updated.emit({
		"hp": c["hp"], "money": c["money"], "alive": c["alive"], "team": c["team"],
		"mode": MatchManager.mode, "unlimited_money": MatchManager.mode == "freeplay",
		"weapon_id": wid, "weapon_name": spec["name"], "hip_crosshair": spec["hip_crosshair"],
		"ammo_mag": v["ammo"] if active_slot != "melee" else 1,
		"ammo_max": MatchManager.spec_of(MatchManager.watched_id if MatchManager.watched_id != "" else combatant_id, wid)["mag_size"],
		"ammo_reserve": v["reserve"] if active_slot != "melee" else 0,
		"reloading": v["reloading"], "reload_progress": v["reload_progress"], "reload_stage": v["reload_stage"], "charge": v["charge"],
		"boost_ratio": float(v["boost"]) / 100.0,
		# Whose eyes the camera is behind ("" = the player's own) and why: "spectate", "killcam" or "final"
		"watching": MatchManager.watched_id, "watch_name": str(v["name"]) if MatchManager.watched_id != "" else "",
		"watch_hp": int(v["hp"]), "watch_kind": watch_kind,
		"boost_recharging": b != null and b.boost < 100.0 and not is_boosting,
		"ads_progress": ads_progress,
		"scoped": ads_progress >= WeaponDB.SCOPE_IN and WeaponDB.is_scoped(wid),
		"scope_type": spec["scope"],
		"mollies": c["mollies"], "flashes": c["flashes"], "smokes": c["smokes"],
		"in_fire": MatchManager.in_fire(c["pos"]),
		"has_kit": c["has_defuse_kit"], "has_bomb": c["has_bomb"],
		"ready_streak": c["ready_streak"], "active_streak": c["active_streak"],
		"streaks": c["streaks"], "streak_score": c["streak_score"],
		"plant_progress": c["planting"], "defuse_progress": c["defusing"],
		"can_plant": snd and c["alive"] and c["has_bomb"] and MatchManager.phase == "live" and _site_here() != "",
		"can_defuse": snd and c["alive"] and (c["team"] == "defense" or MatchManager.mode == "freeplay") and MatchManager.phase == "bomb_planted" and global_position.distance_to(bomb["pos"]) < 2.2,
		"can_pickup_weapon": not pickup.is_empty(),
		"pickup_weapon_name": pickup_name,
		"pickup_progress": float(c.get("pickup_progress", 0.0)),
		"wallrunning": is_wallrunning, "sliding": is_sliding, "speed": b.speed_xz() if b != null else 0.0,
		"throwable": v.get("nade", ""), "throwable_count": int(v.get(MatchManager.NADE_KEYS.get(v.get("nade", ""), ""), 0)),
		"nade": v.get("nade", ""), 
		"flash_blind": blind, "spectating": spectating_id, "respawn_in": c["respawn_timer"],
	})
	_last_blind = blind
