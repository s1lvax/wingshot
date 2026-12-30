class_name ScopeOverlay
extends CanvasLayer

# The view through a rifle's optic. The world camera already zooms (the game sets its field of view); this draws
# the tube, the eye-box shadow and the reticle over it, alive with breathing, sway and recoil. One shader, a
# different reticle per rifle (see `optic` in WeaponDB.VIEW).

var _rect: ColorRect
var _mat: ShaderMaterial
var _open := 0.0
var _lens := Spring3.new(3.2, 0.5)
var _aim := Spring3.new(6.0, 0.45)
var _time := 0.0
var _ring := 0.88

func _ready() -> void:
	layer = 2            # over the weapon's own layer, under the HUD
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/scope_overlay.gdshader")
	_rect.material = _mat
	_rect.visible = false
	add_child(_rect)

func kick(amount: float) -> void:
	_aim.kick(Vector3(randf_range(-0.4, 0.4), -2.2 - amount * 22.0, 0.0))
	_lens.kick(Vector3(randf_range(-0.6, 0.6), 1.6 + amount * 14.0, 0.0))

const KINDS := {"mildot": 0, "cross": 1, "chevron": 2, "post": 3} # and the Mythic ones from 4: see MythicCatalog.RETICLES
const DROP_AT := [100.0, 200.0, 300.0, 400.0]
var debug_state: Dictionary = {}                    # screenshots: stands in for the match's scope state
var debug_kind := ""

# walk: where the stride has the head (Feel.bob); the tube floats after it
func update(delta: float, optic: Dictionary, ads: float, scoped: bool, mouse: Vector2, walk: Vector3, action: String, weapon_id: String = "") -> void:
	_time += delta
	# fully up by the time the match's aim clock is full, however fast the rifle scopes in
	var who := MatchManager.watched_id if MatchManager.watched_id != "" else MatchManager.local_id
	var rise := minf(0.07, float(MatchManager.spec_of(who, weapon_id)["ads_time"]) * (1.0 - WeaponDB.SCOPE_IN) * 0.8)
	_open = move_toward(_open, 1.0 if scoped else 0.0, delta / (rise if scoped else 0.05))
	var pre := smoothstep(0.55, WeaponDB.SCOPE_IN, ads) * 0.75 * (1.0 - _open)
	_rect.visible = _open > 0.0 or pre > 0.01
	if not _rect.visible or optic.is_empty():
		_rect.visible = _rect.visible and not optic.is_empty()
		return
	# What the match says about this scope: how long it has been up, the breath, the sway it has already put on the
	# camera. The reticle never leaves the middle (the shot goes where it is); it is the tube round it that floats.
	var c: Dictionary = debug_state if not debug_state.is_empty() else MatchManager.shown(who)
	var sc: Dictionary = WeaponDB.SCOPE
	var state: String = c.get("breath_state", "")
	var held: float = c.get("scope_time", 0.0)
	var holding := state == "holding"
	var spent := state == "recovering"
	var fov := deg_to_rad(float(WeaponDB.get_spec(weapon_id)["ads_fov"])) if weapon_id != "" else 0.5
	var to_lens := 1.0 / (tan(fov * 0.5) * 2.0 * 0.46)
	var sway: Vector2 = MatchManager.sway_of(c) if scoped else Vector2.ZERO
	var quiet := 0.0 if holding else (2.2 if spent else smoothstep(float(sc["steady_sec"]), float(sc["steady_sec"]) + 0.6, held))
	var breath := Vector3(sin(_time * 0.9) * 0.010, sin(_time * (2.6 if spent else 1.55)) * 0.016, 0.0) * quiet
	_lens.kick(Vector3(-mouse.x, -mouse.y, 0.0) * 0.004)
	var work := 1.0 if action == "bolt" else 0.0
	var drift := Vector3(-sway.x, sway.y, 0.0) * to_lens * 3.0
	var l := _lens.step(breath * 1.6 + walk * 1.8 + drift + Vector3(0.05, 0.035, 0.0) * work, delta)
	var a := _aim.step(Vector3.ZERO, delta)             # recoil only
	# the eye box: wide open on a held breath, closing in a little on a long hard scope, pumping while out of breath
	var hard := clampf((held - float(sc["sway_from"])) / float(sc["sway_grow_sec"]), 0.0, 1.0)
	var ring := float(optic.get("ring", 0.88)) + (0.06 if holding else 0.0) - 0.04 * hard * (0.0 if holding else 1.0) \
		- (0.10 + 0.04 * sin(_time * 2.6 * TAU / 2.0)) * (1.0 if spent else 0.0)
	_ring = lerpf(_ring, ring, 1.0 - exp(-9.0 * delta))
	var kind: String = debug_kind if debug_kind != "" else MythicCatalog.reticle(MatchManager.profile, str(GameConfig.reticles.get(weapon_id, "mildot")))
	var mythic := MythicCatalog.about("reticle", kind)
	var drops := PackedFloat32Array()
	for d: float in WeaponDB.SCOPE.get("chevron_ranges", DROP_AT):   # GAME's four ranges when it lists them
		drops.append(WeaponDB.bullet_drop(weapon_id, d) / d * to_lens if weapon_id != "" else 0.0)
	_mat.set_shader_parameter("open", _open)
	_mat.set_shader_parameter("pre", pre)
	_mat.set_shader_parameter("lens", Vector2(l.x, l.y).limit_length(0.5))
	_mat.set_shader_parameter("aim", Vector2(a.x, a.y).limit_length(0.3))
	_mat.set_shader_parameter("kind", int(KINDS.get(kind, 0)) if mythic.is_empty() else 3 + int(mythic["style"]))
	if not mythic.is_empty():
		for k: Array in [["burn", "color"], ["hot", "hot"]]:
			var ink: Color = mythic[k[1]]
			_mat.set_shader_parameter(k[0], Vector3(ink.r, ink.g, ink.b))
		_mat.set_shader_parameter("moving", 0.0 if GameConfig.static_cosmetics else 1.0)
	_mat.set_shader_parameter("drops", drops)
	_mat.set_shader_parameter("breath", float(c.get("breath", 1.0)))
	_mat.set_shader_parameter("strain", 1.0 if spent else 0.0)
	_mat.set_shader_parameter("style", int(optic.get("style", 0)))
	_mat.set_shader_parameter("posts", float(optic.get("posts", 0.009)))
	_mat.set_shader_parameter("dots", int(optic.get("dots", 4)))
	_mat.set_shader_parameter("tint", optic.get("tint", Color(0.9, 0.95, 1.0)))
	var has_thermal := bool(WeaponDB.WEAPONS.get(weapon_id, {}).get("thermal_scope", false))
	var thermal_amt := clampf(float(c.get("thermal", 0.0)), 0.0, 1.0) if has_thermal else 0.0
	_mat.set_shader_parameter("edge", _ring)
	_mat.set_shader_parameter("thermal_capable", 1.0 if has_thermal else 0.0)
	_mat.set_shader_parameter("thermal", thermal_amt)
