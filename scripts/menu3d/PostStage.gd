class_name PostStage
extends MenuStage
## The command post: a corner of the old market hall with a field post set up in it (PostSet). Three places in one
## room: the home view, the wall where the chosen operator stands, and the equipment bay with the weapon.

const HOME_SPOT := Vector3(-1.25, 0.0, 2.2)      # where the player's operator stands on the home page: close, the whole post behind
const WALL_SPOT := Vector3(-1.9, 0.0, -2.1)     # and on the operators page
const HOME_TURN := -0.80                        # and which way they face, from +Z
const WALL_TURN := -0.28
const BAY := PostSet.BAY
const HELMET := 0.18                            # from the head joint to the top of the helmet
const SOFT := 0.06                              # how far out of focus the room is behind them on the home page
const MOVE := 0.6
# what the camera leans toward while a menu item has the focus
const THINGS := {"play": Vector3(2.3, 0.9, -0.75), "operators": Vector3(-1.9, 1.4, -3.2), "loadout": Vector3(4.6, 1.3, -1.7),
	"career": Vector3(4.6, 1.5, -3.3), "multiplayer": Vector3(2.3, 1.6, -4.0), "settings": Vector3(0.45, 1.5, -3.0)}
# how much of each light a page gets (PostSet.lights); 1 where nothing is said
const LIT := {
	"home": {"wash": 0.0, "bay": 0.45},
	"operator": {"lamp": 0.35, "day": 0.7, "fill": 0.7, "bay": 0.0, "outdoors": 0.0},
	"weapon": {"key": 0.0, "rim": 0.0, "wash": 0.0, "lamp": 0.3, "day": 0.5, "fill": 0.5, "outdoors": 0.0},
}
# how each of them stands on the operators page (MenuPose); at home they all stand at ease
const STANCE := {"veto": "shouldered", "radar": "planted", "diesel": "folded", "vertigo": "low",
	"nitro": "folded", "eclipse": "planted", "tundra": "shouldered", "auditor": "folded"}
const ANCHORS := {"scope": "anchor_eye", "muzzle": "anchor_muzzle", "mag": "anchor_mag", "bolt": "part_bolt", "grip": "anchor_grip"}

var _page := ""
var _thing := ""
var _body: Avatar
var _pose: MenuPose
var _body_key := ""
var _body_want := ""
var _body_yaw := 0.0
var _crown := 1.85                    # how high the top of the head is in the pose they stand in
var _head := Vector3(0, 1.64, 0)      # the head joint as last drawn
var _fresh := 0                       # frames until a new body has taken up its pose
var _gun: Node3D
var _gun_box := AABB()
var _gun_key := ""
var _gun_want := "merlin:carbon"      # something lies in the bay from the start
var _set: PostSet
var _sign: MeshInstance3D             # the operator's callsign on the wall
var _ink: SubViewport                 # and the letters drawn for it
var _shape := 3.0                     # how much wider than tall the word is
var _mix: Dictionary = {}
var _bench := -1.0
var _yaw := 0.0
var _yaw_v := 0.0
var _tilt := 0.0
var _idle := 0.0
var _dim := 1.0
var _dim_to := 1.0
var _lens: CameraAttributesPractical  # none on Low
var _soft := 0.0

# ------------------------------------------------------------------ what the interface calls

## The operator large at 62 % across, down to the thigh; the post behind them.
func show_home(id: String = "", side: String = "attack") -> void:
	_page = "home"
	_want_body(id, side)
	_arm()
	_go(_home_shot(), MOVE)

## Nav focus on the home page: the camera leans a little toward that item's thing. "" = back.
func lean(id: String) -> void:
	_thing = id
	if _page == "home":
		_go(_home_shot(), 0.45)

func show_operator(id: String, side: String) -> void:
	var again := _page == "operator"
	_page = "operator"
	_want_body(id, side)
	_arm()
	_go(_wall_shot(), 0.9 if again else MOVE)

func show_weapon(id: String, finish: String) -> void:
	_page = "weapon"
	_gun_want = id + ":" + finish
	if _gun != null:
		_go(_bay_shot(), MOVE)      # _swap_gun corrects it for another weapon

func set_finish(finish: String) -> void:
	_gun_want = _gun_want.get_slice(":", 0) + ":" + finish

## Pixels of mouse movement. The weapon turns both ways, the operator only round.
func turn(delta: Vector2) -> void:
	_idle = 0.0
	if _page == "weapon":
		_yaw_v = delta.x * 0.35
		_tilt = clampf(_tilt - delta.y * 0.2, -26.0, 14.0)
	else:
		_body_yaw += delta.x * 0.01

## World positions of the named parts of the weapon on show, those it has: scope, muzzle, mag, bolt, grip.
func anchors() -> Dictionary:
	var out := {}
	if _gun != null:
		for k: String in ANCHORS:
			var n := _gun.find_child(ANCHORS[k], true, false) as Node3D
			if n != null:
				out[k] = n.global_position
	return out

## The head joint as drawn, in the world of the stage: read it every frame. Vector3.INF while nobody is there.
func head() -> Vector3:
	return _head if _body != null else Vector3.INF

# ------------------------------------------------------------------ shots

## The top of the helmet at 14 % from the top, the middle of the thigh at the lower edge.
func _home_shot() -> Dictionary:
	var tall := (_crown - 0.68) / 0.86
	var s := shot(HOME_SPOT + Vector3(0, _crown, 0), Vector2(0.62, 0.14), tall, 30.0, -25.0, -1.5)
	if THINGS.has(_thing):
		var eye := place(s).origin
		var to: Vector3 = THINGS[_thing]
		var d := (to - eye).normalized()
		s["yaw"] = lerpf(s["yaw"], -rad_to_deg(atan2(d.x, -d.z)), 0.14)
		s["target"] = (s["target"] as Vector3) + Vector3(d.x, 0, d.z) * 0.076 * tall
	return s

## The top of the head at 9 % from the top, the knee where the interface's strip of portraits begins (80 %).
func _wall_shot() -> Dictionary:
	return shot(WALL_SPOT + Vector3(0, _crown, 0), Vector2(0.64, 0.09), (_crown - 0.48) / 0.71, 30.0, 0.0, 0.0)

func _bay_shot() -> Dictionary:
	var long := maxf(_gun_box.size.z, 0.2)
	var share := 0.62 if long > 0.6 else 0.45
	var c := BAY + Vector3(0, _gun.position.y + _gun_box.get_center().y, 0) if _gun != null else BAY + Vector3(0, 0.3, 0)
	return shot(c, Vector2(0.61, 0.40), long / share / WIDE, 30.0, -90.0, -5.0 + _tilt)

# ------------------------------------------------------------------ bodies and weapons, loaded in a thread

func _want_body(id: String, side: String) -> void:
	_body_want = "" if id == "" else id + ":" + side

func _complete() -> bool:
	return _body_key == _body_want and (_page != "weapon" or _gun_key == _gun_name())

func _animate(delta: float) -> void:
	_subjects()
	_dim = move_toward(_dim, _dim_to, delta * 11.0)
	_light(delta)
	_idle += delta
	_yaw += _yaw_v * delta * (60.0 if _idle < 0.05 else 36.0)
	_yaw_v *= exp(-6.0 * delta)
	if _idle > 3.0 and not still:
		_yaw = lerpf(wrapf(_yaw, -180.0, 180.0), sin(_clock * 0.35) * 9.0, 1.0 - exp(-0.9 * delta))
		_tilt = lerpf(_tilt, 0.0, 1.0 - exp(-1.5 * delta))
	_set.plate.rotation.y = deg_to_rad(_yaw)
	if _page == "weapon" and _gun != null and _t >= 1.0:
		_to = _bay_shot()
	if _body != null:
		_body.rotation.y = PI + _body_yaw + (WALL_TURN if _body.position == WALL_SPOT else HOME_TURN)
		_crown = lerpf(_crown, _head.y + HELMET, 1.0 if _fresh > 0 or still else 1.0 - exp(-1.5 * delta))
		if _fresh > 0 and _sign != null and _sign.visible:
			_place_name()
		_fresh = maxi(_fresh - 1, 0)
		if _page != "weapon":
			_to = _wall_shot() if _page == "operator" else _home_shot()

func _light(delta: float) -> void:
	var page: Dictionary = LIT.get(_page, {})
	for g: String in _set.lights:
		var want: float = page.get(g, 1.0)
		_mix[g] = want if still or _wait != 0 else move_toward(_mix.get(g, want), want, delta * 3.0)
		var part: float = _mix[g] * (_dim if g in ["key", "rim", "wash"] else 1.0)
		for e: Array in _set.lights[g]:
			(e[0] as Light3D).light_energy = float(e[1]) * part
			(e[0] as Light3D).visible = part > 0.01
	if not is_equal_approx(_bench, _mix["bay"]):
		_bench = _mix["bay"]
		_set.sky.set_shader_parameter("bench", maxf(0.0, _bench * 2.0 - 1.0))
	if _lens != null:
		_soft = move_toward(_soft, 1.0 if _page == "home" else 0.0, 1.0 if still or _wait != 0 else delta * 2.5)
		_lens.dof_blur_far_enabled = _soft > 0.01
		_lens.dof_blur_amount = _soft * SOFT * camera.get_viewport().get_visible_rect().size.y / 720.0      # the engine counts it in pixels

func _subjects() -> void:
	var spot := WALL_SPOT if _page == "operator" else HOME_SPOT
	var moves := _body != null and _body.position != spot
	if _body_key != _body_want or moves:
		var id := _body_want.get_slice(":", 0)
		if id == "" or _fetch("res://assets/models/characters/%s.glb" % id) != null:
			_dim_to = 0.0      # the light goes down, and they change in the dark
			if _dim <= 0.0 or still or _wait != 0:
				_dim_to = 1.0
				if _body_key != _body_want:
					_swap_body(id, _body_want.get_slice(":", 1))
					_body_key = _body_want
				_body_yaw = 0.0
				_set.stand.position = spot
				var eye := place(_wall_shot() if _page == "operator" else _home_shot()).origin
				_set.stand.rotation.y = atan2(eye.x - spot.x, eye.z - spot.z)
				if _body != null:
					_body.position = spot
					_pose.take_up(STANCE.get(id, "folded") if _page == "operator" else "ease")
					_fresh = 4
				_paint_name(id if _page == "operator" else "")
				if _page == "operator" and not moves:
					var wide := _wall_shot()
					wide["tall"] = float(wide["tall"]) * 1.12
					_push_in(wide, _wall_shot(), 1.6)
	var gun := _gun_name()
	if _gun_key != gun:
		var path := WeaponDB.get_model_path(gun.get_slice(":", 0), gun.get_slice(":", 1))
		if gun.ends_with(":lod") and ResourceLoader.exists(path.replace(".glb", "_lod.glb")):
			path = path.replace(".glb", "_lod.glb")
		var packed := _fetch(path) as PackedScene
		if packed != null:
			_swap_gun(packed, gun)

func _swap_body(id: String, side: String) -> void:
	if _body != null:
		_body.queue_free()
		_body = null
	if id != "":
		_body = Avatar.showcase(self, id, UI.team_color(side))
		_arm()
		_pose = MenuPose.give(_body, "ease")
		watch_head(_body, func(p: Vector3) -> void: _head = p)

## The rifle they hold is the player's own, in the skin it has now.
func _arm() -> void:
	if _body != null:
		_body.state.weapon_finish = WeaponDB.local_finish(_body.state.weapon_id)

## The weapon that should lie in the bay: the full model on its own page, half the triangles seen from across the room.
func _gun_name() -> String:
	return _gun_want + (":lod" if low or _page != "weapon" else "")

func _swap_gun(packed: PackedScene, key: String) -> void:
	var id := key.get_slice(":", 0)
	var same := _gun_key.get_slice(":", 0) == id
	if _gun != null:
		_gun.queue_free()
	_gun = packed.instantiate()
	_set.plate.add_child(_gun)
	_gun_box = _box_of(_gun)
	_gun_key = key
	# a weapon lies in two rests, a grenade stands on the plate
	var lift := (0.05 + 0.1 * _gun_box.size.z if PostSet.RESTS.has(id) else 0.022) - _gun_box.position.y
	_gun.rotation.y = PI
	_gun.position = Vector3(_gun_box.get_center().x, lift, _gun_box.get_center().z)
	var rests := _set.cradle(id, lift)
	if rests != null:
		_gun.add_child(rests)
	if same:
		return
	_yaw = 0.0 if still else -28.0
	_yaw_v = 0.0 if still else 2.2
	_tilt = 0.0
	_idle = 0.0
	if _page == "weapon":
		if _to.is_empty() or _t < 1.0:
			_go(_bay_shot(), MOVE)
		else:
			var wide := _bay_shot()
			wide["tall"] = float(wide["tall"]) * 1.10
			_push_in(wide, _bay_shot(), 0.45)

## The callsign in stencil letters on the wall behind the operator, as wide as the wall right of the texts allows.
func _paint_name(id: String) -> void:
	if _sign == null:
		_sign = MeshInstance3D.new()
		_sign.mesh = QuadMesh.new()
		_sign.layers = StageKit.SET
		_sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sign.material_override = _set.shader_mat("letters", {"masks": load("res://assets/textures/world/decay_masks.png")})
		add_child(_sign)
	_sign.visible = id != ""
	if id == "":
		return
	if _ink != null:
		_ink.queue_free()
	var f := UI.font("brand")
	var tall := 512
	var px := int(tall / 0.8)      # the capitals of this font are 0.8 of its size
	var word := UIMap.operator_callsign(id)
	var wide := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_ink = SubViewport.new()
	_ink.size = Vector2i(ceili(wide), tall)
	_ink.disable_3d = true
	_ink.transparent_bg = true
	_ink.render_target_update_mode = SubViewport.UPDATE_ONCE
	var brush := Control.new()
	brush.draw.connect(func() -> void: brush.draw_string(f, Vector2(0, tall), word, HORIZONTAL_ALIGNMENT_LEFT, -1, px))
	_ink.add_child(brush)
	add_child(_ink)
	(_sign.material_override as ShaderMaterial).set_shader_parameter("word", _ink.get_texture())
	_shape = wide / tall
	_place_name()

## On the wall where the picture has room for it: from the end of the texts to the right edge, under the top edge.
func _place_name() -> void:
	var eye := place(_wall_shot()).origin
	var half := tan(deg_to_rad(15.0)) * (eye.z - PostSet.NORTH)
	var wide := minf(0.53 * 2.0 * half * WIDE, 1.15 * _shape)
	(_sign.mesh as QuadMesh).size = Vector2(wide, wide / _shape)
	_sign.position = Vector3(eye.x + 0.205 * 2.0 * half * WIDE, eye.y + half * 0.91 - wide / _shape * 0.5, PostSet.NORTH + 0.008)

static func _box_of(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var at: Node3D = mi
		while at != n:
			xf = at.transform * xf
			at = at.get_parent() as Node3D
		var b := xf * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

func _make() -> StageKit:
	_set = PostSet.new(low, "post")
	if not low:
		_lens = CameraAttributesPractical.new()
		_lens.dof_blur_far_distance = 3.2      # they stand at 2.4 m, the table begins at 5
		_lens.dof_blur_far_transition = 5.0
		camera.attributes = _lens
	return _set
