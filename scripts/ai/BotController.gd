class_name BotController
extends CharacterBody3D
## Another player in the world: a bot or a person on the network (the name is kept from the first build).
## It only shows what the match says: it stands where MatchManager puts it, hands its state to the character
## model (CHARS' Avatar when present, a plain stand-in otherwise) and passes on shots, hits and deaths.
## What a bot decides is in BotBrain.gd; the rules are in MatchManager.gd.

var combatant_id: String = ""
var team: String = "defense"
var skin: String = ""
var avatar: Node
var _state: RefCounted
var _hit_areas: Array = []
var _stand_in: Node3D
var _stand_in_gun: Node3D
var _step_dist: float = 0.0
var _was_alive: bool = true
var _revealed: bool = false
var _thermal: float = 0.0
## A second body, the local player's too, that shows the recording while a killcam has the screen and rests otherwise.
## The one of the match is only hidden meanwhile, so nobody falls twice.
var ghost: bool = false
var _stood: bool = false # alive at some moment of this playback so far; if not, the body that lies there stays on screen

func setup(p_id: String, p_team: String = "", _map: Node = null, _fx: Node = null) -> void:
	combatant_id = p_id
	team = p_team

func _ready() -> void:
	collision_layer = 0 if ghost else 2
	collision_mask = 0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = MoveSim.PLAYER_RADIUS
	cap.height = MoveSim.PLAYER_HEIGHT
	col.shape = cap
	col.position = Vector3(0, MoveSim.PLAYER_HEIGHT * 0.5, 0)
	add_child(col)
	var c: Dictionary = MatchManager.combatants.get(combatant_id, {})
	if team == "":
		team = str(c.get("team", "defense"))
	skin = str(c.get("skin", ""))
	if ResourceLoader.exists(PlayerController.AVATAR_PATH):
		avatar = load(PlayerController.AVATAR_PATH).create(self, combatant_id, skin, team, false)
		_state = load(PlayerController.AVATAR_STATE_PATH).new()
		_hit_areas = HitShapes.find_hit_areas(self)
	else:
		_build_stand_in()
	MatchManager.shot_fired.connect(_on_shot_fired)
	if ghost:
		MatchManager.playback_event.connect(func(sig: String, args: Array) -> void:
			if sig == "player_hit" and _stood: _on_player_hit.callv(args)
			elif (sig == "throw_started" or sig == "heavy_started") and _stood: callv("_on_" + sig, args))
		return
	MatchManager.player_hit.connect(_on_player_hit)
	MatchManager.spawned.connect(_on_spawned)
	MatchManager.throw_started.connect(_on_throw_started)
	MatchManager.heavy_started.connect(_on_heavy_started)

## Is this still how the player looks? A change of side or of operator takes a fresh body.
func fits(c: Dictionary) -> bool:
	return team == c["team"] and skin == c["skin"]

## A capsule with a head and a stick for the rifle, in the side's colour: only until the character models are in.
func _build_stand_in() -> void:
	_stand_in = Node3D.new()
	add_child(_stand_in)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#38b6c9") if team == "attack" else (Color("#e8873a") if team == "defense" else Color("#b9b2a0"))
	mat.roughness = 0.8
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.26
	cm.height = 1.5
	body.mesh = cm
	body.material_override = mat
	body.position = Vector3(0, 0.75, 0)
	_stand_in.add_child(body)
	var head_mesh := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.3
	head_mesh.mesh = sm
	head_mesh.material_override = mat
	head_mesh.position = Vector3(0, 1.66, 0)
	_stand_in.add_child(head_mesh)
	_stand_in_gun = Node3D.new()
	_stand_in_gun.position = Vector3(0.2, 1.4, 0)
	_stand_in.add_child(_stand_in_gun)
	var gun := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.08, 0.9)
	gun.mesh = bm
	gun.position = Vector3(0, 0, -0.45)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.12, 0.12, 0.13)
	gun.material_override = gmat
	_stand_in_gun.add_child(gun)

func _process(delta: float) -> void:
	var playing: bool = MatchManager.playback["active"]
	_stood = playing and (_stood or bool(MatchManager.shown(combatant_id).get("alive", false)))
	var c: Dictionary = MatchManager.shown(combatant_id) if ghost else MatchManager.combatants.get(combatant_id, {})
	var on: bool = _stood if ghost else (not playing or (not _stood and not c.get("alive", true)))
	# Whoever the camera is looking through is not drawn: their weapon is in the first-person view instead. Once the bullet
	# cam has left their eyes they are seen like anybody else
	visible = on and not c.is_empty() and (combatant_id != MatchManager.watched_id or (ghost and MatchManager.bullet_cam_active))
	if avatar != null and avatar.has_method("set_resting"):
		# On the host the bodies of the match go on working unseen: shots are judged on them. A client can rest the living
		avatar.set_resting(not on if ghost else (playing and not MatchManager.authority and bool(c.get("alive", false))))
	if c.is_empty() or (ghost and not on):
		return
	var remote: bool = not MatchManager.authority and not ghost
	var yaw: float = c.get("view_yaw", c["yaw"]) if remote else c["yaw"]
	var pitch: float = c.get("view_pitch", c["pitch"]) if remote else c["pitch"]
	var grounded: bool = c["move_state"] == "grounded" or c["move_state"] == "sliding"
	if c["alive"] or _was_alive:
		global_position = MatchManager.get_view_pos(combatant_id) if ghost else MatchManager.live_view_pos(combatant_id)
	_was_alive = c["alive"]
	if avatar != null:
		PlayerController.fill_avatar_state(_state, c, grounded, yaw, pitch)
		avatar.apply(_state)
		var reveal: bool = MatchManager.reveals(combatant_id)
		if reveal != _revealed:
			_revealed = reveal
			avatar.set_revealed(reveal)
		var th: float = MatchManager.thermal_strength_for(combatant_id)
		if absf(th - _thermal) > 0.01:
			_thermal = th
			avatar.set_thermal(th)
		if MatchManager.authority and c["alive"] and not ghost and not _hit_areas.is_empty():
			MatchManager.set_hit_shapes(combatant_id, HitShapes.from_areas(_hit_areas))
	else:
		_stand_in.visible = c["alive"]
		_stand_in.rotation.y = yaw
		_stand_in.scale.y = lerpf(_stand_in.scale.y, 0.47 if c["move_state"] == "sliding" else (0.63 if c["crouching"] else 1.0), minf(1.0, delta * 12.0))
		_stand_in_gun.rotation.x = pitch

func _on_shot_fired(shooter_id: String, weapon_id: String, _from: Vector3, _to: Vector3, info: Dictionary) -> void:
	if shooter_id != combatant_id or avatar == null or bool(info.get("replay", false)) != ghost:
		return
	if WeaponDB.get_spec(weapon_id).get("slot", "") != "melee":
		avatar.fire(info.get("charge", 0.0))
	elif not info.get("heavy", false):      # (that arm went back before: heavy_started)
		avatar.melee()

func _on_player_hit(victim_id: String, _attacker_id: String, amount: int, zone: String, dir: Vector3, killed: bool, weapon_id: String) -> void:
	if victim_id != combatant_id or avatar == null:
		return
	# The characters name the trunk in two parts; the match counts it as one
	var z := "chest" if zone == "body" else zone
	if killed:
		if avatar.has_method("set_resting"):
			avatar.set_resting(false) # a client's, killed in the match while a killcam has the screen: it falls unseen
		avatar.die(dir, z, weapon_id)
	else:
		avatar.flinch(dir, z, amount)

func _on_spawned(id: String) -> void:
	# (on a client the snapshot may still say dead: then the body gets up when that does)
	if id == combatant_id and avatar != null and MatchManager.combatants.get(id, {}).get("alive", false):
		avatar.respawn()

func _on_heavy_started(id: String) -> void:
	if id == combatant_id and avatar != null:
		avatar.melee(true)

func _on_throw_started(id: String, type: String) -> void:
	if id == combatant_id and avatar != null:
		avatar.throw_grenade(type)

## Where a tracer from this player should start (the muzzle when the character model knows it).
func muzzle_position(fallback: Vector3) -> Vector3:
	if avatar != null and avatar.has_method("muzzle_transform"):
		return avatar.muzzle_transform().origin
	return fallback
