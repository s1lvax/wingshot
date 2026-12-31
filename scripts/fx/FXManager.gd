class_name FXManager
extends Node3D
## Every combat effect. One node, made by Main. All of it is pooled: nothing is created while a match runs
## except grenades in flight, so twenty players firing cost the same as one. See CONTRACT-chars.md.

signal flash_blind_applied(intensity: float)
signal screen_trauma_applied(amount: float)

static var instance: FXManager

const BEAM_SHADER := preload("res://shaders/fx_beam.gdshader")
const MARK_SHADER := preload("res://shaders/fx_mark.gdshader")
const RING_SHADER := preload("res://shaders/fx_ring.gdshader")
const WHITEOUT_SHADER := preload("res://shaders/fx_whiteout.gdshader")
const VEIL_SHADER := preload("res://shaders/fx_veil.gdshader")
const KILL_SHADER := preload("res://shaders/mythic_kill.gdshader")
const WAKE_SHADER := preload("res://shaders/mythic_wake.gdshader")
const MAX_BEAMS := 64
const MAX_MARKS := 400
const MAX_CASINGS := 40
const MAX_DROPPED := 10
const MAX_BOLTS := 24
const MAX_FLYING := 8                 # bolts in the air that are drawn
const MAX_SHARDS := MAX_FIRES * UtilityTunables.SHARDS   # pieces of glass: every bottle that can burn at once
const BOLT_LONG := 0.465              # metres, and how far one goes in: by what it hit, MASONRY first
const BOLT_DEEP: Array[float] = [0.07, 0.05, 0.12, 0.04, 0.10, 0.0, 0.14, 0.18, 0.22]
const MAX_LIGHTS := 6
const MAX_RINGS := 4
const MAX_FALLS := 4                  # Mythic kill effects at once: each is FALL_SEC long and FALL_M across
const FALL_SEC := 0.42
const FALL_M := 1.7
const WAKE_SEC := 0.36                # what a player sees of their own Mythic trail: so long, so far from the muzzle, so wide
const WAKE_M := 13.0
const WAKE_WIDE := 0.75
const MAX_FIRES := 3
const BOMB := "res://assets/models/props/bomb.glb"
const BOMB_SIZE := 0.45
const FLAME_SHADER := preload("res://shaders/fx_flame.gdshader")
const MAX_CELLS := 72
const SHEETS := 5
const SHEET_TALL: Array[float] = [1.9, 1.35, 1.05, 0.75, 0.55]
const HEAT_SHADER := preload("res://shaders/fx_heat.gdshader")

# what a surface throws when hit: look -> [kind, dust colour]
const MASONRY := 0
const CERAMIC := 1
const WOOD := 2
const METAL := 3
const GLASS := 4
const WATER := 5
const EARTH := 6
const CLOTH := 7
const FOLIAGE := 8
const LOOKS := {
	"plaster": [MASONRY, Color("#d8d0c0")], "stone": [MASONRY, Color("#a89c88")], "granite": [MASONRY, Color("#9a9995")],
	"cobble": [MASONRY, Color("#8d8a84")], "calcada": [MASONRY, Color("#cfcabb")], "brick": [MASONRY, Color("#a8604a")],
	"concrete": [MASONRY, Color("#a3a29d")], "asphalt": [MASONRY, Color("#5c5b5a")], "hazard": [MASONRY, Color("#6b6a66")],
	"rubble": [MASONRY, Color("#a39a8c")], "rooftile": [CERAMIC, Color("#b5653f")], "azulejo": [CERAMIC, Color("#e9e6de")],
	"tilefloor": [CERAMIC, Color("#cdbfa6")], "tile": [CERAMIC, Color("#cdbfa6")], "wood": [WOOD, Color("#c9a777")],
	"cloth": [CLOTH, Color("#cfc8ba")], "sand": [EARTH, Color("#c9ab7c")], "grass": [EARTH, Color("#5b4a36")],
	"earth": [EARTH, Color("#5b4a36")], "water": [WATER, Color("#dfeaf0")], "metal": [METAL, Color("#8a8d90")],
	"rust": [METAL, Color("#8a4a2a")], "glass": [GLASS, Color("#cfe0e6")], "foliage": [FOLIAGE, Color("#5f7a3a")],
	"leaves": [FOLIAGE, Color("#5f7a3a")], "ivy": [FOLIAGE, Color("#4f6a34")],
}
# weapon -> [tracer speed m/s, tracer width m, flash size m, light energy, smoke puffs, vapour trail]
const GUNS := {
	"shrike": [420.0, 0.030, 0.34, 5.0, 3, false],
	"merlin": [760.0, 0.034, 0.46, 6.5, 4, false],
	"kestrel": [840.0, 0.030, 0.40, 6.0, 3, false],
	"harrier": [980.0, 0.050, 0.72, 10.0, 7, true],
	"peregrine": [900.0, 0.036, 0.52, 7.5, 5, false],
	"acor": [820.0, 0.034, 0.48, 6.5, 4, false],
	"brecha": [520.0, 0.050, 0.76, 10.0, 8, false],
	"estalo": [420.0, 0.030, 0.40, 5.5, 4, false],
	"fagulha": [1200.0, 0.032, 0.30, 4.5, 1, false],
}

var pools: FXPools
var _beams: MultiMesh
var _beam: Array[Dictionary] = []
var _marks: MultiMesh
var _mark_next: int = 0
var _mark_count: int = 0
var _casings: MultiMesh
var _casing: Array[Dictionary] = []
var _bolts: MultiMesh
var _bolt: Array[Dictionary] = []         # crossbow bolts that stay where they struck, oldest first: {at: its tip, ahead is -Z; since; way: how the tail swings; in a body: on, bone, fell}
var _bolts_now: Array[Dictionary] = []    # those of the present while a killcam shows the past
var _dropped: Array[Dictionary] = []      # empty magazines: the same, each with a mesh of its own ("node")
var _shards: MultiMesh                    # what is left of a bottle
var _shard: Array[Dictionary] = []
var _lights: Array[OmniLight3D] = []
var _light_life: PackedFloat32Array = PackedFloat32Array()
var _light_max: PackedFloat32Array = PackedFloat32Array()
var _light_energy: PackedFloat32Array = PackedFloat32Array()
var _rings: Array[MeshInstance3D] = []
var _ring_age: PackedFloat32Array = PackedFloat32Array()
var _ring_size: PackedFloat32Array = PackedFloat32Array()
var _falls: Array[MeshInstance3D] = []    # Mythic kill effects, and how old each is
var _fall_age: PackedFloat32Array = PackedFloat32Array()
var _own: MeshInstance3D                  # what a player sees of their own Mythic trail, and how old it is
var _own_age: float = 0.0
var _grenades: Array[Dictionary] = []
static var cost_usec: int = 0        ## time spent moving smoke, for the lab
var _smokes: Array[Dictionary] = []
# A killcam or replay shows the past: the clouds, fires and throwables of that moment. The present ones are set aside
# meanwhile (the match goes on underneath and keeps changing them) and come back when it ends.
var _past: bool = false
var _smokes_now: Array[Dictionary] = []
var _fires_now := {}
var _fires: Dictionary = {}            # match grenade id -> {slot, cells, left, acc}
var _fire_script: Array[Dictionary] = []   # the lab's own spreading, when no match drives the fire
var _flames: MultiMesh
var _beds: MultiMesh
var _flame_mat: ShaderMaterial
var _bed_mat: ShaderMaterial
var _clock: float = 0.0
var _lab_fire_id: int = -1
var _fire_lights: Array[OmniLight3D] = []
var _fire_heat: Array[MeshInstance3D] = []
var _thrown: Dictionary = {}           # match grenade id -> model
var _drop_nodes: Dictionary = {}       # dropped weapon id -> ground visual node
var _drop_ring_mesh: TorusMesh
var _drop_ring_mat: StandardMaterial3D
var _streaks: Array[Dictionary] = []
var _bomb_node: Node3D
var _bomb_light: OmniLight3D
var _bomb_lamp: MeshInstance3D
var _bomb_pulse: float = 0.0
var _bomb_last_accum: float = 0.0
var _bomb_pos: Vector3
var _blast: Array[Dictionary] = []      # timed follow-ups of big explosions
var _whiteout: ColorRect
var _veil: ColorRect                  # the inside of a smoke cloud: one layer over the screen instead of every puff
var _veil_now: float = 0.0
var _kit: Dictionary = {}             # "id|team" -> streak machine built at load and parked under the map
const PARKED := Vector3(0, -400, 0)
var _warm: int = 4                    # frames left of showing every effect once, too small to see (see _warm_up)
var _warm_skin: MeshInstance3D
var _warm_scope: ColorRect
var _white: float = 0.0
var _after: float = 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _wind := Vector3(0.52, 0.0, 0.3)   # direction times metres a second; the match sets it each round
var _bullet: Dictionary = {}           # bullets in flight: id -> {pos, vel, start, seen, mine, vapour, col}
var _puffs: MultiMesh                  # every smoke cloud's puffs
var _puff_node: MultiMeshInstance3D
var _zones: Array[AABB] = []           # dry growth that burns fast
var _zones_asked: bool = false
var _zones_done: Dictionary = {}       # zone index -> true once scorched
var _scorch: MultiMesh
var _scorch_n: int = 0
var _ash: MeshInstance3D
var _ash_mat: ShaderMaterial
var _ash_acc: float = 0.0

const ASH_SHADER := preload("res://shaders/fx_ash.gdshader")
const MAX_SMOKES := 4
const PUFFS := 8                     # optimized puff count: low overdraw while keeping opaque cover
const MAX_SCORCH := 260
const ASH_TALL := 24.0
var _impacts_this_frame: int = 0

func _enter_tree() -> void:
	instance = self

func _exit_tree() -> void:
	if instance == self:
		instance = null

func _ready() -> void:
	process_priority = 10      # after the bodies: a bolt in one of them goes along with it
	Avatar.JET_SHADER.set_code(JET)
	pools = FXPools.new()
	pools.name = "Particles"
	add_child(pools)
	_ray.collision_mask = 1
	_build_beams()
	_build_marks()
	_build_casings()
	_build_bolts()
	for i in MAX_LIGHTS:
		var l := OmniLight3D.new()
		l.shadow_enabled = false
		l.visible = false
		l.omni_attenuation = 1.6
		add_child(l)
		_lights.append(l)
	_light_life.resize(MAX_LIGHTS)
	_light_max.resize(MAX_LIGHTS)
	_light_energy.resize(MAX_LIGHTS)
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = RING_SHADER
	ring_mat.render_priority = -10      # like the heat: what they bend is the picture without marks, so marks go over it
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	quad.orientation = PlaneMesh.FACE_Y
	for i in MAX_RINGS:
		var r := MeshInstance3D.new()
		r.mesh = quad
		r.material_override = ring_mat
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.visible = false
		add_child(r)
		_rings.append(r)
	_ring_age.resize(MAX_RINGS)
	_ring_size.resize(MAX_RINGS)
	var kill_mat := ShaderMaterial.new()
	kill_mat.shader = KILL_SHADER
	var facing := QuadMesh.new()
	facing.size = Vector2.ONE * FALL_M
	for i in MAX_FALLS:
		var f := MeshInstance3D.new()
		f.mesh = facing
		f.material_override = kill_mat
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.extra_cull_margin = FALL_M
		f.visible = false
		add_child(f)
		_falls.append(f)
	_fall_age.resize(MAX_FALLS)
	var sheet := PlaneMesh.new()
	sheet.subdivide_width = 47
	sheet.subdivide_depth = 23
	_own = MeshInstance3D.new()
	_own.mesh = sheet
	_own.material_override = ShaderMaterial.new()
	(_own.material_override as ShaderMaterial).shader = WAKE_SHADER
	_own.material_override.render_priority = 101 # (over the fog, like the arc of a throw)
	_own.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_own.extra_cull_margin = WAKE_M
	_own.visible = false
	add_child(_own)
	MatchManager.player_hit.connect(func(victim_id: String, attacker_id: String, _amount: int, _zone: String, _dir: Vector3, killed: bool, _weapon: String) -> void:
		if killed and not MatchManager.playback["active"]:
			kill_effect(victim_id, attacker_id))
	var heat_mat := ShaderMaterial.new()
	heat_mat.shader = HEAT_SHADER
	heat_mat.render_priority = -10      # before the marks and every particle: over them it cuts the burnt ground off along its foot
	var hn := NoiseTexture2D.new()
	hn.width = 128
	hn.height = 128
	hn.seamless = true
	hn.noise = FastNoiseLite.new()
	heat_mat.set_shader_parameter(&"noise_tex", hn)
	var hq := QuadMesh.new()
	for i in MAX_FIRES:
		var fl := OmniLight3D.new()
		fl.light_color = Color(1.0, 0.46, 0.13)
		fl.omni_range = UtilityTunables.FIRE_REACH
		fl.light_specular = 0.2
		fl.shadow_enabled = false
		fl.visible = false
		add_child(fl)
		_fire_lights.append(fl)
		var h := MeshInstance3D.new()
		h.mesh = hq
		h.material_override = heat_mat
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.visible = false
		add_child(h)
		_fire_heat.append(h)
	_build_whiteout()
	_build_kit()
	_build_flames()
	_puffs = _multimesh(pools.puff_mesh(), MAX_SMOKES * PUFFS, "SmokePuffs")
	_puff_node = get_node("SmokePuffs")
	_scorch = _multimesh(_marks.mesh, MAX_SCORCH, "Scorch")
	_build_ash()
	_build_shards()
	MatchManager.playback_event.connect(_on_playback_event)
	MatchManager.bullet_landed.connect(_on_bullet_landed)
	MatchManager.grenade_bounced.connect(_on_grenade_bounced, CONNECT_DEFERRED)      # (it asks the map, which is in the middle of the match's step just now)
	MatchManager.explosion.connect(func(type: String, pos: Vector3, _radius: float) -> void:
		if type == "molly_fizzle" and not _past:      # (Main hands on the ones that go off)
			_shatter(pos, false))

func clear_all() -> void:
	for g in _grenades:
		if is_instance_valid(g["node"]):
			g["node"].queue_free()
	_grenades.clear()
	_smokes.clear()
	_puffs.visible_instance_count = 0
	_veil.visible = false
	_veil_now = 0.0
	_bullet.clear()
	_zones_done.clear()
	_zones_asked = false
	_scorch_n = 0
	_scorch.visible_instance_count = 0
	_ash.visible = false
	_fires.clear()
	_fire_script.clear()
	_flames.visible_instance_count = 0
	_beds.visible_instance_count = 0
	for i in MAX_FIRES:
		_fire_lights[i].visible = false
		_fire_heat[i].visible = false
	for n: Node in _thrown.values():
		n.queue_free()
	_thrown.clear()
	for n: Node in _drop_nodes.values():
		n.queue_free()
	_drop_nodes.clear()
	for s in _streaks:
		_park(s)
	_streaks.clear()
	_blast.clear()
	_beam.clear()
	_beams.visible_instance_count = 0
	_casing.clear()
	_shard.clear()
	_shards.visible_instance_count = 0
	for d in _dropped:
		(d["node"] as Node3D).queue_free()
	_dropped.clear()
	_bolt.clear()
	_bolts_now.clear()
	_bolts.visible_instance_count = 0
	_casings.visible_instance_count = 0
	_mark_next = 0
	_mark_count = 0
	_marks.visible_instance_count = 0
	for l in _lights:
		l.visible = false
	for r in _rings:
		r.visible = false
	for f in _falls:
		f.visible = false
	_own.visible = false
	if is_instance_valid(_bomb_node):
		_bomb_node.queue_free()
	_bomb_node = null
	_bomb_light = null
	_white = 0.0
	_after = 0.0
	_whiteout.visible = false
	pools.clear()

# ------------------------------------------------------------------ shots

func spawn_tracer(from_pos: Vector3, to_pos: Vector3, color: Color) -> void:
	if not MatchManager.playback["active"]:
		return
	_tracer(from_pos, to_pos, color, 800.0, 0.034, false)

func tracer(weapon_id: String, from_pos: Vector3, to_pos: Vector3, trail: Dictionary = {}) -> void:
	var g: Array = GUNS.get(weapon_id, GUNS["merlin"])
	var col: Color = WeaponDB.get_spec(weapon_id).get("tracer_color", Color(1.0, 0.85, 0.55))
	_tracer(from_pos, to_pos, tinted(col, trail), g[0], g[1], g[5], tinted(VAPOUR, trail))

const VAPOUR := Color(0.8, 0.86, 0.9)

## The colour of a Mythic trail in place of a round's own, every bit as bright: it is as easy to see where a shot came from.
static func tinted(plain: Color, trail: Dictionary) -> Color:
	if trail.is_empty():
		return plain
	var c := (trail["color"] as Color).srgb_to_linear().lerp((trail["hot"] as Color).srgb_to_linear(), 0.3).lerp(Color.WHITE, 0.2)
	c *= plain.get_luminance() / c.get_luminance()
	return Color(c, plain.a)

## The first metres of a Mythic trail, for the one whose shot it is: nobody else is told more by it than by any other shot.
func _wake(from_pos: Vector3, to_pos: Vector3, trail: Dictionary) -> void:
	var dist := minf(from_pos.distance_to(to_pos), WAKE_M)
	if dist < 1.0:
		return
	var dir := from_pos.direction_to(to_pos)
	_own.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT), from_pos)
	_own_age = 0.0
	_own.visible = true
	var mat: ShaderMaterial = _own.material_override
	mat.set_shader_parameter(&"own", dist)
	mat.set_shader_parameter(&"style", trail["style"])
	mat.set_shader_parameter(&"ink", trail["color"])
	mat.set_shader_parameter(&"hot", trail["hot"])
	mat.set_shader_parameter(&"power", 2.8)

## (As with a kill effect, a slow killcam shows it as slowly, and it only fades for a player who wants nothing to move by itself.)
func _update_own(delta: float) -> void:
	if not _own.visible:
		return
	_own_age += delta * (float(MatchManager.playback["speed"]) if MatchManager.playback["active"] else 1.0)
	var k := _own_age / WAKE_SEC
	_own.visible = k < 1.0
	var mat: ShaderMaterial = _own.material_override
	mat.set_shader_parameter(&"left", 1.0 - k * k)
	var moved := 0.35 if GameConfig.static_cosmetics else k
	mat.set_shader_parameter(&"reach", WAKE_WIDE * (1.0 - 0.5 * (1.0 - moved) * (1.0 - moved)))
	mat.set_shader_parameter(&"now", moved * WAKE_SEC)
	mat.set_shader_parameter(&"run", moved * 6.0)

func _tracer(from_pos: Vector3, to_pos: Vector3, color: Color, speed: float, width: float, vapour: bool, air: Color = VAPOUR) -> void:
	var dist := from_pos.distance_to(to_pos)
	if dist < 0.5 or _beam.size() >= MAX_BEAMS:
		return
	_beam.append({"a": from_pos, "b": to_pos, "dir": (to_pos - from_pos) / dist, "dist": dist, "speed": speed,
		"w": width, "col": color, "t": 0.0, "kind": 0})
	if vapour and _beam.size() < MAX_BEAMS:
		_beam.append({"a": from_pos, "b": to_pos, "dir": (to_pos - from_pos) / dist, "dist": dist, "speed": speed,
			"w": 0.03, "col": air, "t": 0.0, "kind": 1})

## Flash, smoke and light at a muzzle. `xf`: -Z is the direction of fire.
func muzzle(weapon_id: String, xf: Transform3D) -> void:
	var g: Array = GUNS.get(weapon_id, [])
	if g.is_empty():
		return
	var pos := xf.origin
	var dir := -xf.basis.z.normalized()
	var size: float = g[2]
	pools.emit(FXPools.FLASH, pos + dir * size * 0.25, Vector3.ZERO, Color(1.0, 0.86, 0.6, 1.0), size)
	pools.emit(FXPools.FLASH, pos + dir * size * 0.55, dir * 2.0, Color(1.0, 0.7, 0.35, 0.8), size * 0.7)
	pools.burst(FXPools.FIREBALL, 2, pos + dir * size * 0.3, dir, 0.3, 0.8, 2.6, Color(1.0, 0.72, 0.4, 0.5), size * 0.4, size * 0.6)
	pools.burst(FXPools.HAZE, g[4], pos + dir * 0.1, dir, 0.35, 0.6, 2.6, Color(0.72, 0.72, 0.72, 0.3), 0.2, 0.36)
	pools.burst(FXPools.SPARK, 2, pos, dir, 0.35, 5.0, 11.0, Color(1.0, 0.8, 0.5, 1.0), 0.012, 0.022)
	light(pos + dir * 0.3, Color(1.0, 0.8, 0.55), g[3], 7.0 + size * 6.0, 0.06)

## The round in the air. The flash at the muzzle is not drawn here: another player's body draws its own
## in `Avatar.fire()` (it knows where its muzzle really is) and the local player's is the weapon view's.
func shot(weapon_id: String, muzzle_xf: Transform3D, hit_pos: Vector3, first_person: bool = false, shooter_id: String = "") -> void:
	if not MatchManager.playback["active"]:
		return
	var trail := MythicCatalog.of(shooter_id, "trail")
	if first_person and not trail.is_empty():
		_wake(muzzle_xf.origin, hit_pos, trail)
	if float(WeaponDB.get_spec(weapon_id).get("muzzle_speed", 0.0)) > 0.0:
		return # a round that really flies is drawn from the match's list, in a killcam from the recorded one: see bullets()
	tracer(weapon_id, muzzle_xf.origin, hit_pos, trail)

## Rifle bullets in flight, as the match lists them: `{id, owner, weapon, pos, vel}`. Everyone but the shooter
## sees a faint streak behind each; the shooter sees nothing, except the vapour trail Tormenta leaves for all.
func bullets(list: Array, viewer_id: String) -> void:
	var trails_on: bool = MatchManager.playback["active"]
	var seen := {}
	for b: Dictionary in list:
		var id: Variant = b["id"]
		var w := str(b.get("weapon", ""))
		# (a crossbow's bolt is slow enough to be followed by the one who shot it)
		var bolt: bool = WeaponDB.get_spec(w).has("stick_sec")
		if not trails_on and not bolt:
			continue
		seen[id] = true
		var e: Dictionary = _bullet.get(id, {})
		if e.is_empty():
			var trail := MythicCatalog.of(str(b.get("owner", "")), "trail")
			e = {"start": b.get("from", b["pos"]), "mine": str(b.get("owner", "")) == viewer_id and viewer_id != "" and not bolt, "bolt": bolt,
				"vapour": trails_on and bool(GUNS.get(w, GUNS["merlin"])[5]), "air": tinted(VAPOUR, trail),
				"col": tinted(WeaponDB.get_spec(w).get("tracer_color", Color(1.0, 0.85, 0.55)), trail), "pos": b["pos"]}
			_bullet[id] = e
		if e["pos"] != b["pos"] or not e.has("seen"):
			e["seen"] = _clock
		e["pos"] = b["pos"]
		e["vel"] = b["vel"]
	for id: Variant in _bullet.keys():
		if not seen.has(id):
			var e: Dictionary = _bullet[id]
			var a: Vector3 = e["start"]
			var z: Vector3 = e["pos"]
			if trails_on and e["vapour"] and a.distance_to(z) > 0.5 and _beam.size() < MAX_BEAMS:
				# the trail stays in the air a moment after the round has landed
				_beam.append({"a": a, "b": z, "dir": a.direction_to(z), "dist": a.distance_to(z), "speed": 1e6,
					"w": 0.2, "col": e["air"], "t": 0.0, "kind": 1})
			_bullet.erase(id)

func light(pos: Vector3, color: Color, energy: float, reach: float, life: float) -> void:
	# take a free light, or the one closest to going out
	var best := 0
	for i in MAX_LIGHTS:
		if _light_life[i] <= 0.0:
			best = i
			break
		if _light_life[i] < _light_life[best]:
			best = i
	var l := _lights[best]
	l.global_position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.visible = true
	_light_life[best] = life
	_light_max[best] = life
	_light_energy[best] = energy

# ------------------------------------------------------------------ impacts

func spawn_impact(pos: Vector3, normal: Vector3, surface_look: String, is_flesh: bool = false) -> void:
	if is_flesh:
		blood(pos, -normal, "chest")
	else:
		impact(pos, normal, surface_look, -normal)

func impact(pos: Vector3, normal: Vector3, surface_look: String, dir: Vector3 = Vector3.ZERO, weapon_id: String = "") -> void:
	_impacts_this_frame += 1
	if _impacts_this_frame > 14:
		return
	var s: Array = LOOKS.get(surface_look, LOOKS["stone"])
	var kind: int = s[0]
	var col: Color = s[1]
	var power := 1.6 if weapon_id == "harrier" else (0.8 if weapon_id == "shrike" else 1.0)
	var n := normal.normalized()
	# debris leaves between the surface normal and the mirror of the shot
	var out := n
	if dir.length_squared() > 0.01:
		out = (n * 1.4 + dir.normalized().bounce(n)).normalized()
	var p := pos + n * 0.03
	var dust := Color(col.r, col.g, col.b, 0.55)
	match kind:
		MASONRY:
			pools.burst(FXPools.DUST, int(4 * power), p, out, 0.5, 1.2, 4.5 * power, dust, 0.22, 0.42)
			pools.burst(FXPools.HAZE, 2, p, n, 0.3, 0.3, 0.9, Color(col.r, col.g, col.b, 0.3), 0.45, 0.8)
			pools.burst(FXPools.CHUNK, int(7 * power), p, out, 0.75, 2.0, 7.0, col.darkened(0.15), 0.015, 0.05)
			_mark(pos, n, 0, col, 0.13 * power)
		CERAMIC:
			pools.burst(FXPools.DUST, int(3 * power), p, out, 0.4, 1.2, 4.0, Color(0.86, 0.84, 0.8, 0.5), 0.18, 0.32)
			pools.burst(FXPools.CHUNK, int(9 * power), p, out, 0.8, 3.0, 8.5, col, 0.02, 0.055)
			_mark(pos, n, 1, Color(0.80, 0.74, 0.66), 0.17 * power)
		WOOD:
			pools.burst(FXPools.DUST, 2, p, out, 0.4, 0.8, 2.5, Color(0.72, 0.62, 0.46, 0.45), 0.16, 0.28)
			pools.burst(FXPools.CHUNK, int(8 * power), p, out, 0.6, 2.0, 6.5, Color("#d6b98a"), 0.012, 0.03)
			_mark(pos, n, 2, Color("#d9bf93"), 0.17 * power)
		METAL:
			pools.burst(FXPools.SPARK, int(12 * power), p, out, 0.7, 5.0, 16.0, Color(1.0, 0.78, 0.42, 1.0), 0.03, 0.07)
			pools.burst(FXPools.HAZE, 1, p, n, 0.2, 0.3, 0.8, Color(0.5, 0.48, 0.45, 0.2), 0.12, 0.2)
			if surface_look == "rust":
				pools.burst(FXPools.DUST, 3, p, out, 0.5, 1.0, 3.0, Color(0.55, 0.30, 0.18, 0.5), 0.06, 0.14)
			_mark(pos, n, 3, col, 0.11 * power)
			light(p, Color(1.0, 0.75, 0.45), 1.6, 3.0, 0.05)
		GLASS:
			pools.burst(FXPools.CHUNK, int(10 * power), p, out, 0.8, 2.0, 7.0, Color(0.85, 0.92, 0.95), 0.008, 0.025)
			pools.burst(FXPools.SPARK, 3, p, out, 0.8, 2.0, 5.0, Color(0.9, 0.95, 1.0, 0.7), 0.01, 0.02)
			_mark(pos, n, 4, Color.WHITE, 0.2)
		WATER:
			pools.burst(FXPools.DROP, int(14 * power), p, Vector3.UP, 0.35, 2.5, 6.5 * power, Color(0.86, 0.92, 0.95, 0.75), 0.03, 0.08)
			pools.burst(FXPools.HAZE, 3, p, Vector3.UP, 0.6, 0.5, 1.6, Color(0.9, 0.94, 0.96, 0.2), 0.2, 0.45)
		EARTH:
			pools.burst(FXPools.DUST, int(5 * power), p, out, 0.5, 1.0, 4.0, dust, 0.24, 0.46)
			pools.burst(FXPools.CHUNK, int(6 * power), p, out, 0.7, 2.0, 5.5, col.darkened(0.3), 0.012, 0.035)
		CLOTH:
			pools.burst(FXPools.DUST, 3, p, out, 0.5, 0.6, 2.0, dust, 0.06, 0.13)
			pools.burst(FXPools.LEAF, 4, p, out, 0.8, 0.8, 2.5, col, 0.02, 0.04)
		FOLIAGE:
			pools.burst(FXPools.LEAF, int(9 * power), p, out, 0.9, 1.0, 4.0, col, 0.035, 0.07)
			pools.burst(FXPools.DUST, 1, p, out, 0.4, 0.5, 1.5, Color(0.5, 0.56, 0.4, 0.25), 0.08, 0.14)

## The far side of a wall a bullet went through: a jet of dust along the bullet's path.
func exit_puff(pos: Vector3, normal: Vector3, surface_look: String, dir: Vector3) -> void:
	var s: Array = LOOKS.get(surface_look, LOOKS["stone"])
	var col: Color = s[1]
	var d := dir.normalized() if dir.length_squared() > 0.01 else normal
	pools.burst(FXPools.DUST, 7, pos, d, 0.22, 3.0, 9.0, Color(col.r, col.g, col.b, 0.6), 0.09, 0.2)
	pools.burst(FXPools.HAZE, 3, pos, d, 0.3, 0.8, 2.2, Color(col.r, col.g, col.b, 0.25), 0.22, 0.4)
	pools.burst(FXPools.CHUNK, 9, pos, d, 0.35, 4.0, 11.0, col.darkened(0.1), 0.015, 0.045)
	_mark(pos, normal, 0 if s[0] != METAL else 3, col.lightened(0.2), 0.2)

## Restrained: a short dark mist where the round struck and a small spatter on a wall close behind.
func blood(pos: Vector3, dir: Vector3, zone: String = "chest") -> void:
	var d := dir.normalized() if dir.length_squared() > 0.01 else Vector3.FORWARD
	var n := 5 if zone == "head" else 4
	pools.burst(FXPools.DUST, n, pos, d, 0.45, 0.8, 3.0, Color(0.30, 0.03, 0.03, 0.6), 0.10, 0.2)
	pools.burst(FXPools.DROP, 6, pos, d, 0.5, 1.5, 4.5, Color(0.28, 0.02, 0.02, 0.9), 0.012, 0.028)
	_ray.from = pos + d * 0.3
	_ray.to = pos + d * 1.8
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty():
		_mark(hit["position"], hit["normal"], 6, Color.WHITE, randf_range(0.16, 0.26))

func _mark(pos: Vector3, normal: Vector3, kind: int, color: Color, size: float) -> void:
	var n := normal.normalized()
	var x := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	if kind != 2:
		x = x.rotated(n, randf() * TAU)
	var y := n.cross(x)
	var i := _mark_next
	_mark_next = (_mark_next + 1) % MAX_MARKS
	_mark_count = mini(_mark_count + 1, MAX_MARKS)
	_marks.visible_instance_count = _mark_count
	# each mark sits a hair further out than the last so overlapping marks do not flicker
	var lift := 0.004 + 0.00002 * float(i)
	if n.y > 0.7:
		lift += 0.02       # the paving that is seen lies a little above the floor that is walked on
	_marks.set_instance_transform(i, Transform3D(Basis(x * size, y * size, n), pos + n * lift))
	_marks.set_instance_color(i, color)
	_marks.set_instance_custom_data(i, Color(float(kind), randf(), 0, 0))

# ------------------------------------------------------------------ bolts that stay where they struck

## The match says so for walls and props (`bolt_stuck`, through Main); those that hit somebody are found by themselves.
func stick_bolt(pos: Vector3, dir: Vector3, _normal: Vector3, look: String) -> void:
	_stick(_bolts_now if _past else _bolt, pos, dir, look)

func _on_bullet_landed(_shooter_id: String, weapon_id: String, pos: Vector3, info: Dictionary) -> void:
	if info["hit_id"] != "" and WeaponDB.get_spec(weapon_id).has("stick_sec"):
		_stick_in(_bolts_now if _past else _bolt, info["hit_id"], pos, info["dir"], info["zone"])

func _stick(list: Array[Dictionary], pos: Vector3, dir: Vector3, look: String) -> void:
	var kind: int = LOOKS.get(look, LOOKS["stone"])[0]
	if kind == WATER:
		return      # gone
	var d := dir.normalized()
	_add_bolt(list, {"at": Transform3D(_along(d), pos + d * BOLT_DEEP[kind])})

func _stick_in(list: Array[Dictionary], id: String, pos: Vector3, dir: Vector3, zone: String) -> void:
	for av: Avatar in get_tree().get_nodes_in_group(&"avatars"):
		if av.combatant_id == id:
			var hit := av.pierced(pos, dir.normalized(), zone)
			_add_bolt(list, {"at": av.limb(hit[0]).affine_inverse() * Transform3D(_along(dir.normalized()), hit[1]), "on": av, "bone": hit[0], "fell": av.is_dead()})
			return

func _add_bolt(list: Array[Dictionary], b: Dictionary) -> void:
	b["since"] = _clock
	b["way"] = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0).normalized()
	b["at"] = (b["at"] as Transform3D) * Transform3D(Basis(Vector3.BACK, randf() * TAU), Vector3.ZERO)
	list.append(b)
	if list.size() > MAX_BOLTS:
		list.pop_front()

static func _along(dir: Vector3) -> Basis:
	return Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)

## Where it is now: its tip, and ahead of it -Z.
func _bolt_at(b: Dictionary) -> Transform3D:
	return b["at"] if not b.has("on") else ((b["on"] as Avatar).limb(b["bone"]) * (b["at"] as Transform3D)).orthonormalized()

func _update_bolts() -> void:
	var stay: float = WeaponDB.get_spec("virote")["stick_sec"]
	var n := 0
	for i in range(_bolt.size() - 1, -1, -1):
		var b: Dictionary = _bolt[i]
		var t: float = _clock - float(b["since"])
		var av: Avatar = b["on"] if is_instance_valid(b.get("on")) else null
		if t >= stay or b.has("on") and (av == null or b["fell"] and not av.is_dead()):      # (somebody on their feet again has none)
			_bolt.remove_at(i)
			continue
		var seen := true
		if av != null:
			b["fell"] = av.is_dead()
			seen = av.is_visible_in_tree() and not av.first_person
		var xf := _bolt_at(b)
		if t < 0.6:      # the tail swings, the tip is held fast
			xf.basis *= Basis(b["way"], 0.07 * exp(-t * 8.0) * sin(t * 140.0))
		elif t > stay - 0.2:
			xf.basis *= Basis.from_scale(Vector3((stay - t) * 5.0, (stay - t) * 5.0, 1.0))
		if seen:
			_show_bolt(n, xf)
			n += 1
	for e: Dictionary in _bullet.values():
		var vel: Vector3 = e["vel"]
		if e["bolt"] and vel.length_squared() > 1.0 and n < MAX_BOLTS + MAX_FLYING:
			var head: Vector3 = (e["pos"] as Vector3) + vel * minf(_clock - float(e["seen"]), 0.034)
			if head.distance_to(e["start"]) > BOLT_LONG:
				_show_bolt(n, Transform3D(_along(vel.normalized()), head))
				n += 1
	_bolts.visible_instance_count = n

func _show_bolt(n: int, tip: Transform3D) -> void:
	_bolts.set_instance_transform(n, tip.translated_local(Vector3(0, 0, BOLT_LONG)))
	_bolts.set_instance_color(n, Color.WHITE)

# ------------------------------------------------------------------ what bodies kick up

func step_dust(pos: Vector3, look: String, strength: float) -> void:
	var s: Array = LOOKS.get(look, LOOKS["stone"])
	if s[0] == WATER:
		pools.burst(FXPools.DROP, 5, pos, Vector3.UP, 0.6, 1.0, 2.6, Color(0.86, 0.92, 0.95, 0.6), 0.02, 0.05)
		return
	if s[0] == METAL or s[0] == GLASS:
		return
	var c: Color = s[1]
	pools.burst(FXPools.DUST, 3, pos, Vector3.UP, 1.2, 0.2, 0.8, Color(c.r, c.g, c.b, 0.36 * strength), 0.26, 0.44)

func land_dust(pos: Vector3, look: String, strength: float) -> void:
	var s: Array = LOOKS.get(look, LOOKS["stone"])
	var c: Color = s[1]
	for i in 10:
		var a := TAU * i / 10.0
		var d := Vector3(cos(a), 0.12, sin(a))
		pools.emit(FXPools.DUST, pos + d * 0.2 + Vector3(0, 0.05, 0), d * (1.2 + 2.6 * strength), Color(c.r, c.g, c.b, 0.34 * strength), 0.16 + 0.12 * strength)
	pools.burst(FXPools.HAZE, 3, pos + Vector3(0, 0.1, 0), Vector3.UP, 0.8, 0.2, 0.7, Color(c.r, c.g, c.b, 0.14 * strength), 0.3, 0.5)

func slide_scrape(pos: Vector3, vel: Vector3, look: String) -> void:
	var s: Array = LOOKS.get(look, LOOKS["stone"])
	var c: Color = s[1]
	var back := -vel.normalized() if vel.length_squared() > 0.1 else Vector3.BACK
	if s[0] == MASONRY or s[0] == CERAMIC or s[0] == METAL:
		pools.burst(FXPools.SPARK, 2, pos + Vector3(0, 0.04, 0), (back + Vector3.UP * 0.5).normalized(), 0.5, 2.0, 6.0, Color(1.0, 0.72, 0.36, 1.0), 0.02, 0.045)
	if s[0] != METAL:
		pools.burst(FXPools.DUST, 1, pos + Vector3(0, 0.06, 0), (back + Vector3.UP * 0.3).normalized(), 0.6, 0.5, 1.6, Color(c.r, c.g, c.b, 0.26), 0.14, 0.24)

## The flame of the thrusters, on the two cones every body carries (Avatar._build_jets): an ion jet two fingers wide that
## leaves the suit at the small of the back, under the pack of those who have one, down and a little backwards past the hips.
## White heart, cyan, amber where it cools at the tip. It is all there is: it grows out of the nozzle and draws back into it
## with `power`, and leaves nothing in the air.
const JET := """shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, fog_disabled;
instance uniform float power = 1.0;
const vec3 WAY = vec3(0.0, -0.36, -0.13);      // from the nozzle to the tip, in metres (+z is the body's front)
varying float along;      // 0 at the nozzle, 1 at the tip
varying float on;
varying vec3 axis;
void vertex() {
	on = smoothstep(0.0, 0.8, power);      // (a body shakes the number a little every frame, the flame stands still)
	along = 0.5 - VERTEX.y / 0.42;
	NORMAL = normalize(vec3(VERTEX.x, VERTEX.z * -0.34, VERTEX.z * 0.94));      // straight out from WAY
	VERTEX = NORMAL * mix(0.034, 0.010, along) * sqrt(on) + vec3(0.0, 0.08, 0.16) + WAY * along * on;
	axis = (MODELVIEW_MATRIX * vec4(WAY, 0.0)).xyz;
}
void fragment() {
	float left = clamp(1.0 - along, 0.0, 1.0);
	float face = abs(dot(normalize(NORMAL), VIEW)) / max(0.2, length(cross(VIEW, normalize(axis))));      // 1 in the middle, 0 at its edge
	float a = smoothstep(0.3, 0.95, face) * left * smoothstep(0.0, 0.10, along) * on;
	vec3 col = mix(vec3(0.0, 0.45, 0.95), vec3(1.6, 0.64, 0.08), smoothstep(0.35, 0.9, along));
	col = mix(col, vec3(2.0, 3.0, 3.0), smoothstep(0.90, 1.0, face) * left);
	a *= exp(VERTEX.z * 0.012);      // (it dims with the distance by itself: fog would light up the whole cone)
	ALBEDO = col * a;
	ALPHA = a;
}
"""

func thrust_wash(_pos: Vector3, _dt: float) -> void:
	pass # (every body calls it while it burns: no smoke and no dust, nothing between a rifle and what it looks at)

func spawn_casing(world_pos: Vector3, right_dir: Vector3, up_dir: Vector3) -> void:
	if _casing.size() >= MAX_CASINGS:
		_casing.pop_front()
	_casing.append({"p": world_pos, "v": right_dir * randf_range(1.6, 2.6) + up_dir * randf_range(1.4, 2.4),
		"rot": Basis(Vector3(randf(), randf(), randf()).normalized(), randf() * TAU),
		"spin": Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20)), "life": 4.0, "rung": false, "rest": false})

## A part of a weapon let fall, an empty magazine: what falls is a copy of it as it is now.
func drop_part(part: Node3D, v: Vector3) -> Node3D:
	if _dropped.size() >= MAX_DROPPED:
		(_dropped.pop_front()["node"] as Node3D).queue_free()
	var copy := part.duplicate(0) as Node3D
	add_child(copy)
	copy.global_transform = part.global_transform
	copy.visible = true
	_dropped.append({"node": copy, "p": copy.global_position, "v": v, "rot": copy.global_basis, "spin": Vector3(randf_range(-5, -2), randf_range(-2, 2), randf_range(1, 4)), "life": 9.0, "rung": false, "rest": false})
	return copy

# ------------------------------------------------------------------ throwables (flash, smoke, molly)

## The match decides where a throwable is and when it goes off; this draws it. `MatchManager.grenades`
## is followed by itself (see _update_thrown); the match calls this when one goes off.
func grenade_explode(gtype: String, pos: Vector3, radius: float = 0.0) -> void:
	if _past and gtype != "smoke":
		return      # it goes off in the match, behind the killcam: only a cloud outlasts that
	match gtype:
		"flash":
			flash_explode(pos)
		"smoke":
			smoke_explode(pos, radius if radius > 0.5 else 4.8)
		"molly":
			_shatter(pos, true)
			molly_explode(pos, radius if radius > 0.5 else 3.2)

# names the first build called
func _spawn_smoke_cloud(pos: Vector3) -> void:
	smoke_explode(pos)

func _spawn_explosion_flash(pos: Vector3) -> void:
	flash_explode(pos)

## The thing in the air.
func grenade_model(gtype: String) -> ThrowableVisual:
	return ThrowableVisual.new(gtype)

## Only for scenes with no match running (the effects lab): throws one with simple bounces.
func throw_grenade(gtype: String, owner_id: String, origin: Vector3, dir: Vector3) -> void:
	if not (gtype in ["flash", "smoke", "molly"]):
		return
	var node := grenade_model(gtype)
	add_child(node)
	node.global_position = origin
	_grenades.append({
		"type": gtype, "owner": owner_id, "node": node,
		"vel": dir.normalized() * 17.5 + Vector3(0, 3.8, 0),
		"fuse": 1.5 if gtype == "flash" else 1.7,
	})
	AudioManager.play_3d("grenade_throw", origin, 1.0, 30.0)

func _detonate_grenade(g: Dictionary) -> void:
	var pos: Vector3 = g["node"].global_position
	var gtype: String = g["type"]
	if gtype != "molly":
		AudioManager.play_3d("grenade_" + gtype, pos, 5.0, 75.0)
	grenade_explode(gtype, pos)

## Ground fire: the bottle bursts, the patch spreads out over a second, burns about seven, and a smoke
## cloud that reaches it puts it out. `life` is the match's to give.
## The match's fire: `cells` are the pieces of ground burning now (it grows over the first second and loses
## pieces to smoke); an empty list puts it out. Called on every change, not every frame.
func fire(grenade_id: int, cells: PackedVector3Array, seconds_left: float) -> void:
	if _past:
		# a killcam has the screen: remembered, and lit when it is over
		_fires_now[grenade_id] = [cells, _clock + seconds_left]
		return
	# the match's fire takes over from the one its explosion has just asked for (molly_explode), or there are two in one place
	if grenade_id >= 0 and not cells.is_empty():
		_fire_script.clear()
		for id: int in _fires.keys():
			if id < 0:
				_burn(id, PackedVector3Array(), 0.0)
	_burn(grenade_id, cells, seconds_left)

func _burn(grenade_id: int, cells: PackedVector3Array, seconds_left: float, quiet: bool = false) -> void:
	var f: Dictionary = _fires.get(grenade_id, {})
	var fresh := f.is_empty()
	if fresh:
		if cells.is_empty():
			return
		var slot := -1
		for i in MAX_FIRES:
			if not _fire_lights[i].visible:
				slot = i
				break
		f = {"slot": slot, "cells": [] as Array[Dictionary], "left": seconds_left, "acc": 0.0}
		_fires[grenade_id] = f
		if slot >= 0:
			_fire_lights[slot].visible = true
			_fire_lights[slot].light_energy = 0.0
			_fire_heat[slot].visible = GameConfig.graphics_quality != "low"      # (it needs a copy of the whole screen)
	if fresh and not quiet:
		var up := cells[0] + Vector3(0, 0.2, 0)
		pools.burst(FXPools.FIREBALL, 8, up, Vector3.UP, 1.5, 1.0, 4.0, Color(1.0, 0.30, 0.05, 0.8), 0.5, 1.0, 0.3)
		pools.burst(FXPools.SPARK, 20, up, Vector3.UP, 1.6, 3.0, 9.0, Color(1.0, 0.7, 0.3, 1.0), 0.02, 0.05)
		light(up + Vector3(0, 0.5, 0), Color(1.0, 0.6, 0.25), 9.0, 12.0, 0.25)
	f["left"] = seconds_left
	var have: Array[Dictionary] = f["cells"]
	for c in have:
		if c["out"]:
			continue
		var still := false
		for p in cells:
			if p.distance_squared_to(c["pos"]) < 0.01:
				still = true
				break
		if still:
			c["dies"] = _clock + seconds_left
		else:
			# smothered: it sinks and leaves a breath of grey
			c["out"] = true
			c["dies"] = minf(c["dies"], _clock + 0.7)
			pools.burst(FXPools.HAZE, 3, c["pos"] + Vector3(0, 0.4, 0), Vector3.UP, 0.8, 0.5, 1.4, Color(0.6, 0.6, 0.6, 0.3), 0.5, 0.9, 0.4)
	for p in cells:
		var known := false
		for c in have:
			if not c["out"] and p.distance_squared_to(c["pos"]) < 0.01:
				known = true
				break
		if not known:
			var dry := _zone_at(p) >= 0
			have.append({"pos": p, "born": _clock - (1.0 if quiet else 0.0), "dies": _clock + seconds_left, "seed": randf(), "out": false,
				"first": have.is_empty(), "dry": dry})
			if dry and not quiet:
				# dry growth catches with a rush: burning stalks and sparks thrown ahead of the flames
				pools.burst(FXPools.EMBER, 14, p + Vector3(0, 0.3, 0), Vector3.UP, 1.3, 1.5, 5.5, Color(1.0, 0.6, 0.18, 1.0), 0.014, 0.03, 0.5)
				pools.burst(FXPools.LEAF, 6, p + Vector3(0, 0.3, 0), Vector3.UP, 1.2, 1.5, 4.0, Color(0.09, 0.07, 0.05, 1.0), 0.03, 0.07, 0.5)
				pools.burst(FXPools.FIREBALL, 2, p + Vector3(0, 0.5, 0), Vector3.UP, 0.8, 1.0, 2.5, Color(1.0, 0.5, 0.15, 0.6), 0.5, 0.9, 0.3)
			_mark(p, Vector3.UP, 5, Color.WHITE, 1.3)     # the burn stays when the fire is gone
	_fire_rebuild()

## A molly with no match behind it (the lab): the same picture, spreading by its own clock.
func molly_explode(pos: Vector3, radius: float = 3.0, life: float = 7.0) -> void:
	var space := get_world_3d().direct_space_state
	_ray.from = pos + Vector3(0, 0.4, 0)
	_ray.to = pos + Vector3(0, -3.0, 0)
	var ground := space.intersect_ray(_ray)
	var centre: Vector3 = ground["position"] if not ground.is_empty() else pos
	var id := _lab_fire_id
	_lab_fire_id -= 1
	var all := PackedVector3Array([centre])
	_fire_script.append({"t": 0.0, "id": id, "cells": all.duplicate(), "left": life})
	for ring in [1, 2]:
		for k in 6:
			var ang := TAU * (float(k) + (0.5 if ring == 2 else 0.0)) / 6.0
			var p := centre + Vector3(cos(ang), 0.0, sin(ang)) * radius * (0.45 if ring == 1 else 0.85)
			_ray.from = centre + Vector3(0, 0.5, 0)
			_ray.to = p + Vector3(0, 0.5, 0)
			if not space.intersect_ray(_ray).is_empty():
				continue
			_ray.from = p + Vector3(0, 0.5, 0)
			_ray.to = p + Vector3(0, -1.2, 0)
			var hit := space.intersect_ray(_ray)
			if not hit.is_empty():
				all.append(hit["position"])
		_fire_script.append({"t": 0.3 * ring, "id": id, "cells": all.duplicate(), "left": life - 0.3 * ring})
	_fire_script.append({"t": life, "id": id, "cells": PackedVector3Array(), "left": 0.0})

func _fire_rebuild() -> void:
	var nb := 0
	var ns := 0
	for f: Dictionary in _fires.values():
		for c: Dictionary in f["cells"]:
			if nb >= MAX_CELLS:
				break
			var pos: Vector3 = c["pos"]
			var sd: float = c["seed"]
			_beds.set_instance_transform(nb, Transform3D(Basis.from_scale(Vector3.ONE * 2.9), pos + Vector3(0, 0.05 + 0.002 * nb, 0)))
			_beds.set_instance_custom_data(nb, Color(sd, c["born"], c["dies"], 0.0))
			nb += 1
			for j in SHEETS:
				var r := fposmod(sd * 13.7 + j * 0.37, 1.0)
				var ang := sd * TAU + j * 2.4
				var tall := SHEET_TALL[j] * (0.8 + 0.45 * r) * (1.25 if c["first"] else 1.0) * (1.45 if c.get("dry", false) else 1.0)
				var off := Vector3(cos(ang), 0.0, sin(ang)) * (0.15 + 0.55 * r) * (0.0 if j == 0 else 1.0)
				_flames.set_instance_transform(ns, Transform3D(Basis.from_scale(Vector3(tall * 0.5 + 0.55, tall, 1.0)), pos + off))
				_flames.set_instance_custom_data(ns, Color(fposmod(sd + j * 0.173, 1.0), float(c["born"]) + j * 0.1, c["dies"], 0.0))
				ns += 1
	_beds.visible_instance_count = nb
	_flames.visible_instance_count = ns

func _build_flames() -> void:
	var noise := NoiseTexture2D.new()
	noise.width = 256
	noise.height = 256
	noise.seamless = true
	noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.014
	fn.fractal_octaves = 3
	noise.noise = fn
	for is_bed: bool in [true, false]:
		var mat := ShaderMaterial.new()
		mat.shader = FLAME_SHADER
		mat.set_shader_parameter(&"noise_tex", noise)
		mat.set_shader_parameter(&"bed", is_bed)
		(_veil.material as ShaderMaterial).set_shader_parameter(&"noise_tex", noise)
		mat.render_priority = -6 if is_bed else -5      # over marks and heat, under smoke and embers
		var quad := QuadMesh.new()
		quad.material = mat
		if is_bed:
			_bed_mat = mat
			_beds = _multimesh(quad, MAX_CELLS, "FireBeds")
		else:
			_flame_mat = mat
			_flames = _multimesh(quad, MAX_CELLS * SHEETS, "Flames")

func flash_explode(pos: Vector3) -> void:
	light(pos, Color(1.0, 1.0, 0.96), 60.0, 34.0, 0.16)
	pools.emit(FXPools.FLASH, pos, Vector3.ZERO, Color(0.86, 0.93, 1.0, 0.32), 7.0)
	pools.emit(FXPools.FLASH, pos, Vector3.ZERO, Color(1, 1, 1, 1), 3.0)
	pools.burst(FXPools.SPARK, 34, pos, Vector3.UP, 2.0, 7.0, 24.0, Color(1.0, 0.95, 0.84, 1.0), 0.02, 0.05)
	pools.burst(FXPools.HAZE, 6, pos, Vector3.UP, 1.3, 0.5, 1.8, Color(0.30, 0.32, 0.35, 0.42), 0.3, 0.7, 0.1)
	_ring(pos, UtilityTunables.FLASH_RING)
	_ray.from = pos + Vector3(0, 0.1, 0)
	_ray.to = pos + Vector3(0, -0.8, 0)
	var under := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not under.is_empty():
		_mark(under["position"], under["normal"], 5, Color(1, 1, 1, 0.8), 0.55)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var to_flash := pos - cam.global_position
	var dist := to_flash.length()
	if dist > 28.0:
		return
	_ray.from = cam.global_position
	_ray.to = pos
	if not get_world_3d().direct_space_state.intersect_ray(_ray).is_empty():
		return
	# looking at it blinds fully; with your back to it you still get a wash
	var facing := (-cam.global_transform.basis.z).dot(to_flash / maxf(dist, 0.01))
	var amount := clampf((1.0 - dist / 28.0) * 1.5, 0.0, 1.0) * clampf(0.28 + 0.72 * smoothstep(-0.2, 0.6, facing), 0.0, 1.0)
	if amount < 0.08:
		return
	whiteout(amount)
	# the ringing in the ears is audio's: it listens to this
	flash_blind_applied.emit(amount)

## Full-screen white that holds, then the last frame seen fading out. `amount` 0..1.
func whiteout(amount: float) -> void:
	# a client with no picture (headless, dedicated) has nothing to burn into the eye
	if DisplayServer.get_name() == "headless":
		return
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return
	img.resize(480, 270, Image.INTERPOLATE_BILINEAR)
	(_whiteout.material as ShaderMaterial).set_shader_parameter(&"burn", ImageTexture.create_from_image(img))
	_white = maxf(_white, 0.55 + amount * 1.6)
	_after = maxf(_after, 1.0 + amount * 2.6)
	_whiteout.visible = true

## A smoke cloud: fourteen large soft puffs held on the cloud's centre. The centre goes down the wind, slides along a wall
## it meets and never through it; puffs stop short of walls, so the cloud fills an alley and spreads in a square.
## In a match the centre and size are the host's (`MatchManager.grenades`), so what is seen is what blocks sight.
func smoke_explode(pos: Vector3, radius: float = 4.8) -> void:
	var into := _smokes_now if _past else _smokes
	if into.size() >= MAX_SMOKES:
		into.pop_front()
	into.append(_cloud(pos, radius))
	if not _past:
		_smoke_burst(pos)

func _smoke_burst(pos: Vector3) -> void:
	pools.burst(FXPools.HAZE, 8, pos + Vector3(0, 0.2, 0), Vector3.UP, 1.2, 1.0, 3.0, Color(0.34, 0.38, 0.43, 0.4), 0.4, 0.8)

func _cloud(pos: Vector3, radius: float) -> Dictionary:
	var centre := pos + Vector3(0, 1.3, 0)
	var puffs: Array[Dictionary] = []
	for i in PUFFS:
		var y := 1.0 - 2.0 * (i + 0.5) / PUFFS
		var r := sqrt(1.0 - y * y)
		var a := i * 2.39996
		var frac := 0.85 if i % 2 == 0 else 0.52
		if i < 2:
			frac = 0.12
		puffs.append({"off": Vector3(cos(a) * r, y * 0.55, sin(a) * r).normalized() * frac, "reach": 0.0, "at": centre,
			"size": randf_range(1.35, 1.65), "rot": randf() * TAU, "shade": randf_range(0.42, 0.52), "free": 1.0})
	return {"pos": centre, "puffs": puffs, "age": 0.0, "life": 15.5, "radius": radius, "id": -1,
		"open": 0.5, "next": 0, "fade": 1.0}

## The round's wind: direction times metres a second. Smoke, embers and the ash wall lean with it.
func set_wind(wind: Vector3) -> void:
	_wind = Vector3(wind.x, 0.0, wind.z)

## True if a smoke cloud is between two points (for bots and name tags: smoke blocks sight honestly).
func smoke_blocks(from: Vector3, to: Vector3) -> bool:
	for s in _smokes:
		if s["age"] < 0.9 or s["age"] > s["life"] - 1.5:
			continue
		var c: Vector3 = s["pos"]
		var ab := to - from
		var t := clampf((c - from).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		if (from + ab * t).distance_to(c) < float(s["radius"]) * 0.85:
			return true
	return false

func _ring(pos: Vector3, size: float) -> void:
	for i in MAX_RINGS:
		if not _rings[i].visible:
			_rings[i].visible = true
			_rings[i].global_position = pos
			_ring_age[i] = 0.0
			_ring_size[i] = size
			return

## The killer's Mythic kill effect about whoever falls, if they have one on. It takes FALL_SEC of the match: a slow killcam
## shows it as slowly.
func kill_effect(victim_id: String, killer_id: String) -> void:
	var how := MythicCatalog.of(killer_id, "kill")
	var eyes := MatchManager.watched_id if MatchManager.watched_id != "" else MatchManager.local_id
	if how.is_empty() or victim_id in [killer_id, eyes] or not MatchManager.combatants.has(victim_id):
		return
	var i := _falls.find_custom(func(f: MeshInstance3D) -> bool: return not f.visible)
	if i < 0:
		i = 0 # (four at once: the first makes room)
	_fall_age[i] = 0.0
	_falls[i].global_transform = Transform3D(Basis.IDENTITY, MatchManager.get_view_pos(victim_id) + Vector3(0, 1.05, 0))
	if not MatchManager.dedicated:
		for key: String in ["ink", "hot", "style"]:
			_falls[i].set_instance_shader_parameter(key, how["color" if key == "ink" else key])
		_falls[i].set_instance_shader_parameter(&"at", Vector3.ZERO)
	_falls[i].visible = true
	light(_falls[i].global_position, how["color"], 1.6, 3.2, 0.3)

func _update_falls(delta: float) -> void:
	var speed: float = MatchManager.playback["speed"] if MatchManager.playback["active"] else 1.0
	for i in MAX_FALLS:
		if not _falls[i].visible:
			continue
		_fall_age[i] += delta * speed
		var k := _fall_age[i] / FALL_SEC
		_falls[i].visible = k < 1.0
		# (one picture of it that fades, for a player who wants nothing to move by itself)
		if not MatchManager.dedicated:
			_falls[i].set_instance_shader_parameter(&"at", Vector3(k, _fall_age[i], 1.0) if not GameConfig.static_cosmetics else Vector3(0.38, 0.0, 1.0 - k))

# ------------------------------------------------------------------ the bomb

func update_bomb_visual(state: String, pos: Vector3) -> void:
	if state == "exploded":
		bomb_explode(_bomb_pos if is_instance_valid(_bomb_node) else pos)
	if state == "defused" and is_instance_valid(_bomb_node) and _bomb_light != null:      # it lies there, dark, until the round is over
		_bomb_light.queue_free()
		_bomb_light = null
		(_bomb_lamp.material_override as StandardMaterial3D).emission_energy_multiplier = 0.0
		return
	if state == "none" or state == "carried" or state == "exploded" or state == "defused":
		if is_instance_valid(_bomb_node):
			_bomb_node.queue_free()
			_bomb_node = null
		return
	var new := not is_instance_valid(_bomb_node)
	if new:
		_bomb_node = Node3D.new()
		_bomb_node.name = "WorldBomb"
		var inst: Node3D = (load(BOMB) as PackedScene).instantiate()
		inst.scale = Vector3.ONE * BOMB_SIZE
		_bomb_node.add_child(inst)
		for part: GeometryInstance3D in inst.find_children("*", "GeometryInstance3D", true, false):
			part.visibility_range_begin = 0.7      # not from inside: whoever carried it falls down where it drops
		# the armed lamp: a small lens that is dark between beeps
		_bomb_lamp = MeshInstance3D.new()
		var lens := SphereMesh.new()
		lens.radius = 0.022
		lens.height = 0.044
		_bomb_lamp.mesh = lens
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.25, 0.02, 0.02)
		lm.emission_enabled = true
		lm.emission = Color(1.0, 0.12, 0.06)
		lm.emission_energy_multiplier = 0.0
		_bomb_lamp.material_override = lm
		_bomb_lamp.position = Vector3(0, 0.2, 0)
		_bomb_node.add_child(_bomb_lamp)
		_bomb_light = OmniLight3D.new()
		_bomb_light.light_color = Color(1.0, 0.16, 0.10)
		_bomb_light.light_energy = 0.0
		_bomb_light.omni_range = 7.0
		_bomb_light.position = Vector3(0, 0.3, 0)
		_bomb_node.add_child(_bomb_light)
		add_child(_bomb_node)
		_bomb_pulse = 0.0
		_bomb_last_accum = 0.0
	if new or pos != _bomb_pos:
		_bomb_node.global_transform = _bomb_spot(pos, state == "planted")
	_bomb_pos = pos

## Where it is seen: on the ground, and a planted one where the hands of whoever planted it have put it.
func _bomb_spot(pos: Vector3, planted: bool) -> Transform3D:
	var near := 0.6
	var spot := Transform3D(Basis(), pos)
	for av: Avatar in (get_tree().get_nodes_in_group(&"avatars") if planted else []):
		var away := Vector2(av.global_position.x - pos.x, av.global_position.z - pos.z).length()
		if av.sets_down() and away < near and absf(av.global_position.y - pos.y) < 1.0:
			near = away
			spot = Transform3D(Basis(Vector3.UP, av.work_yaw), av.work_at)
	_ray.from = spot.origin + Vector3(0, 0.2, 0)
	_ray.to = spot.origin - Vector3(0, 6.0, 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty():
		spot.origin = hit["position"]
	return spot

## Where the bomb lies, INF when it does not.
func bomb_at() -> Vector3:
	return _bomb_node.global_position if is_instance_valid(_bomb_node) else Vector3.INF

## Authoritative dropped weapons lying on the ground for hold-E pickup.
func sync_dropped_weapons(drops: Array) -> void:
	var seen := {}
	for d: Dictionary in drops:
		var did := int(d["id"])
		seen[did] = true
		var node: Node3D = _drop_nodes.get(did)
		if not is_instance_valid(node):
			var wid: String = str(d["weapon_id"])
			var finish: String = str(d.get("finish", "carbon"))
			node = Node3D.new()
			node.name = "DroppedWeapon_%d" % did
			var model_path := WeaponDB.get_model_path(wid, finish)
			if ResourceLoader.exists(model_path):
				var inst := (load(model_path) as PackedScene).instantiate() as Node3D
				SkinCatalog.apply_skin(inst, finish)
				inst.position = Vector3(0.0, 0.06, 0.0)
				inst.rotation = Vector3(0.0, float(d.get("yaw", 0.0)), PI * 0.5)
				node.add_child(inst)
			if _drop_ring_mesh == null:
				_drop_ring_mesh = TorusMesh.new()
				_drop_ring_mesh.inner_radius = 0.28
				_drop_ring_mesh.outer_radius = 0.34
				_drop_ring_mesh.rings = 24
				_drop_ring_mesh.ring_segments = 6
				_drop_ring_mat = StandardMaterial3D.new()
				_drop_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_drop_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_drop_ring_mat.albedo_color = Color(0.96, 0.80, 0.36, 0.55)
				_drop_ring_mat.no_depth_test = false
			var ring := MeshInstance3D.new()
			ring.mesh = _drop_ring_mesh
			ring.material_override = _drop_ring_mat
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.position = Vector3(0.0, 0.02, 0.0)
			node.add_child(ring)
			add_child(node)
			_drop_nodes[did] = node
		node.global_position = d["pos"]
	for did: int in _drop_nodes.keys():
		if not seen.has(did):
			if is_instance_valid(_drop_nodes[did]):
				_drop_nodes[did].queue_free()
			_drop_nodes.erase(did)

func bomb_explode(pos: Vector3) -> void:
	var p := pos + Vector3(0, 0.5, 0)
	light(p + Vector3(0, 2.0, 0), Color(1.0, 0.7, 0.36), 90.0, 70.0, 0.9)
	light(p + Vector3(0, 6.0, 0), Color(1.0, 0.5, 0.2), 30.0, 90.0, 2.4)
	pools.emit(FXPools.FLASH, p + Vector3(0, 1, 0), Vector3.ZERO, Color(1, 0.95, 0.85, 1), 26.0)
	pools.burst(FXPools.FIRE, 40, p, Vector3.UP, 1.8, 6.0, 26.0, Color(1.0, 0.6, 0.2, 1.0), 7.0, 14.0, 3.0)
	pools.burst(FXPools.FIREBALL, 40, p + Vector3(0, 1, 0), Vector3.UP, 1.1, 3.0, 15.0, Color(1.0, 0.42, 0.1, 0.9), 10.0, 18.0, 4.0)
	pools.burst(FXPools.SPARK, 160, p, Vector3.UP, 1.8, 14.0, 46.0, Color(1.0, 0.78, 0.4, 1.0), 0.05, 0.14)
	pools.burst(FXPools.CHUNK, 170, p, Vector3.UP, 1.5, 8.0, 30.0, Color(0.3, 0.27, 0.24), 0.05, 0.22)
	for i in 28:
		var a := TAU * i / 28.0
		var d := Vector3(cos(a), 0.05, sin(a))
		pools.emit(FXPools.DUST, p + d, d * randf_range(14.0, 24.0), Color(0.6, 0.56, 0.5, 0.6), randf_range(1.4, 2.4))
		pools.emit(FXPools.HAZE, p + d * 2.0, d * randf_range(3.0, 7.0), Color(0.42, 0.4, 0.37, 0.5), randf_range(2.0, 3.4))
	_ring(pos + Vector3(0, 0.3, 0), 46.0)
	_ring(pos + Vector3(0, 2.5, 0), 28.0)
	_ray.from = pos + Vector3(0, 0.5, 0)
	_ray.to = pos + Vector3(0, -1.5, 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty():
		_mark(hit["position"], hit["normal"], 5, Color.WHITE, 9.0)
	# the column that stands over the site after the flash, and the embers that keep falling
	for k in 9:
		_blast.append({"t": 0.12 + k * 0.16, "pos": p, "k": k})
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		var d := cam.global_position.distance_to(pos)
		screen_trauma_applied.emit(clampf(1.6 - d / 60.0, 0.35, 1.0))
		if d < 30.0:
			whiteout(clampf(0.3 - d / 100.0, 0.03, 0.3))

# ------------------------------------------------------------------ streaks

## World visual of a streak being called in. "kite" circles overhead, "stoop" is a burst at the player,
## "eyrie" hangs over the player and pulses.
func streak(id: String, owner_pos: Vector3, team: String = "attack") -> void:
	var col: Color = Avatar.TEAM_COLORS.get(team, Color.WHITE)
	if id == "stoop":
		_ring(owner_pos + Vector3(0, 0.2, 0), 7.0)
		pools.burst(FXPools.FIRE, 16, owner_pos + Vector3(0, 0.9, 0), Vector3.UP, 1.4, 2.0, 7.0, Color(0.6, 0.8, 1.0, 0.7), 0.3, 0.6)
		pools.burst(FXPools.SPARK, 30, owner_pos + Vector3(0, 0.9, 0), Vector3.UP, 1.9, 4.0, 12.0, Color(0.7, 0.85, 1.0, 1.0), 0.02, 0.05)
		light(owner_pos + Vector3(0, 1, 0), Color(0.6, 0.8, 1.0), 8.0, 9.0, 0.3)
	var key := "%s|%s" % [id, team]
	var root: Node3D = _kit.get(key)
	if root == null or root.position != PARKED:
		# a second one of the same kind in the air at once: built now
		root = Node3D.new()
		add_child(root)
		root.add_child(FXKit.build(id, col))
	var model := root.get_child(0)
	root.scale = Vector3.ONE
	var dur: float = {"kite": 6.0, "stoop": 10.0, "eyrie": 8.0, "emp": 30.0}.get(id, 6.0)
	_streaks.append({"id": id, "node": root, "model": model, "pos": owner_pos, "age": 0.0, "life": dur, "col": col, "pulse": 0.0})

## The streak machines in both team colours, built once and kept under the map, so calling one in builds nothing
## and compiles nothing in the middle of a fight.
func _build_kit() -> void:
	for id: String in ["kite", "stoop", "eyrie", "emp"]:
		for team: String in ["attack", "defense", "ffa"]:
			var root := Node3D.new()
			add_child(root)
			root.add_child(FXKit.build(id, Avatar.TEAM_COLORS[team]))
			root.position = PARKED
			_kit["%s|%s" % [id, team]] = root

func _park(s: Dictionary) -> void:
	var node: Node3D = s["node"]
	if not is_instance_valid(node):
		return
	if _kit.values().has(node):
		node.position = PARKED
		node.rotation = Vector3.ZERO
	else:
		node.queue_free()

# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	_clock += delta
	_impacts_this_frame = 0
	_update_beams(delta)
	_update_own(delta)
	_update_casings(delta)
	for i in MAX_LIGHTS:
		if _light_life[i] > 0.0:
			_light_life[i] -= delta
			var k := maxf(_light_life[i] / _light_max[i], 0.0)
			_lights[i].light_energy = _light_energy[i] * k * k
			_lights[i].visible = _light_life[i] > 0.0
	for i in MAX_RINGS:
		if _rings[i].visible:
			_ring_age[i] += delta
			var life := 0.22 + _ring_size[i] * 0.012
			var k := _ring_age[i] / life
			if k >= 1.0:
				_rings[i].visible = false
			else:
				var sz := _ring_size[i] * (1.0 - pow(1.0 - k, 2.5))
				_rings[i].scale = Vector3(sz, 1.0, sz)
				if not MatchManager.dedicated:
					_rings[i].set_instance_shader_parameter(&"strength", 1.0 - k)
	_update_falls(delta)
	_follow_playback()
	_follow_match()
	_update_bolts()
	_update_ash(delta)
	_update_grenades(delta)
	var t0 := Time.get_ticks_usec()
	_update_smokes(delta)
	cost_usec += Time.get_ticks_usec() - t0
	_update_fires(delta)
	_update_shards(delta)
	_update_thrown(delta)
	_update_bomb(delta)
	_update_streaks(delta)
	for i in range(_blast.size() - 1, -1, -1):
		var b: Dictionary = _blast[i]
		b["t"] -= delta
		if b["t"] <= 0.0:
			var k: int = b["k"]
			var base: Vector3 = b["pos"]
			pools.burst(FXPools.HAZE, 9, base + Vector3(0, 1.5 + k * 1.3, 0), Vector3.UP, 0.9, 1.5, 5.0, Color(0.13, 0.12, 0.11, 0.85), 6.0, 10.0, 2.5)
			pools.burst(FXPools.FIREBALL, 4, base + Vector3(0, 1.0 + k * 0.9, 0), Vector3.UP, 0.8, 2.0, 6.0, Color(1.0, 0.36, 0.08, 0.6), 4.0, 7.0, 2.0)
			pools.burst(FXPools.SPARK, 12, base + Vector3(0, 3.0 + k, 0), Vector3.UP, 2.4, 2.0, 9.0, Color(1.0, 0.6, 0.25, 1.0), 0.04, 0.09, 2.0)
			_blast.remove_at(i)
	if _whiteout.visible:
		_white = maxf(0.0, _white - delta)
		_after = maxf(0.0, _after - delta)
		var m := _whiteout.material as ShaderMaterial
		m.set_shader_parameter(&"white", clampf(_white / 0.55, 0.0, 1.0))
		m.set_shader_parameter(&"after", clampf(_after / 1.6, 0.0, 1.0))
		if _after <= 0.0 and _white <= 0.0:
			_whiteout.visible = false
	if _warm > 0:
		_warm_up()

## A shader is built by the driver the first time something is drawn with it, and that frame waits. So in the first
## frames of a match every effect is drawn once in front of the camera at no size: the first smoke, flash, fire or
## streak of the round then finds its shader ready.
func _warm_up() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or MatchManager.combatants.is_empty() or get_viewport().disable_3d: # (a guest has the players' list before the world is drawn)
		return
	_warm -= 1
	var at := cam.global_position - cam.global_basis.z * 1.5
	var all: Array[MultiMesh] = [_puffs, _flames, _beds, _beams, _scorch, _marks, _casings, _bolts, _shards]
	if _warm == 3:
		ThrowableVisual.warm_up(self, at)
		for kind: int in FXPools.SPEC:
			pools.emit(kind, at, Vector3.ZERO, Color(0.5, 0.5, 0.5, 0.004), 0.001)
		_ring(at, 0.002)
		_falls[0].global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.0005), at)
		_falls[0].visible = true
		_fall_age[0] = 0.0
		_wake(at, at + Vector3.FORWARD * 2.0, MythicCatalog.TRAILS["void_ribbon"])
		_own.scale = Vector3.ONE * 0.0005
		if _warm_skin == null:
			_warm_skin = MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.01, 0.01)
			_warm_skin.mesh = q
			var sm := ShaderMaterial.new()
			sm.shader = load("res://shaders/weapon_skin.gdshader")
			sm.set_shader_parameter(&"pattern_id", 10)
			sm.set_shader_parameter(&"motion_scale", 1.0)
			sm.set_shader_parameter(&"base_color", Color("#0d0818"))
			sm.set_shader_parameter(&"accent_color", Color("#a64dff"))
			_warm_skin.material_override = sm
			add_child(_warm_skin)
		_warm_skin.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.0005), at)
		if _warm_scope == null and _veil != null and _veil.get_parent() != null:
			_warm_scope = ColorRect.new()
			_warm_scope.size = Vector2(1.0, 1.0)
			_warm_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_warm_scope.modulate.a = 0.004
			var ssm := ShaderMaterial.new()
			ssm.shader = load("res://shaders/scope_overlay.gdshader")
			_warm_scope.material = ssm
			_veil.get_parent().add_child(_warm_scope)
	if _warm > 0:
		for m in all:
			if m.visible_instance_count == 0:
				m.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), at))
				m.visible_instance_count = 1
		_fire_heat[0].global_position = at
		_fire_heat[0].scale = Vector3.ONE * 0.001
		_fire_heat[0].visible = true
		_whiteout.visible = true
		_veil.color.a = 0.004
		_veil.visible = true
		return
	for m in [_flames, _beds]:
		if _fires.is_empty():
			m.visible_instance_count = 0
	_scorch.visible_instance_count = _scorch_n
	_marks.visible_instance_count = _mark_count
	_shards.visible_instance_count = _shard.size()
	if _fires.is_empty():
		_fire_heat[0].visible = false
	if is_instance_valid(_warm_skin):
		_warm_skin.queue_free()
		_warm_skin = null
	if is_instance_valid(_warm_scope):
		_warm_scope.queue_free()
		_warm_scope = null

func _update_grenades(delta: float) -> void:
	if _grenades.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for i in range(_grenades.size() - 1, -1, -1):
		var g: Dictionary = _grenades[i]
		var node: ThrowableVisual = g["node"]
		g["fuse"] -= delta
		g["vel"].y -= 18.0 * delta
		var cur: Vector3 = node.global_position
		var nxt: Vector3 = cur + g["vel"] * delta
		_ray.from = cur
		_ray.to = nxt
		var hit := space.intersect_ray(_ray)
		if not hit.is_empty():
			var n: Vector3 = hit["normal"]
			if (g["vel"] as Vector3).length() > 3.0:
				pools.burst(FXPools.DUST, 2, hit["position"], n, 0.6, 0.4, 1.2, Color(0.7, 0.66, 0.6, 0.25), 0.08, 0.14)
			g["vel"] = g["vel"].bounce(n) * 0.48
			if g["vel"].length() < 0.8:
				g["vel"] = Vector3.ZERO
			nxt = (hit["position"] as Vector3) + n * 0.05
			node.bounced()
		_ray.from = nxt
		_ray.to = nxt + Vector3.DOWN * 0.6
		var under := space.intersect_ray(_ray)
		node.follow(nxt, -INF if under.is_empty() else (under["position"] as Vector3).y, delta, i, g["vel"])
		if g["fuse"] <= 0.0:
			_detonate_grenade(g)
			node.queue_free()
			_grenades.remove_at(i)

func _update_smokes(delta: float) -> void:
	var n := 0
	var space := get_world_3d().direct_space_state if not _smokes.is_empty() else null
	var live: Variant = _grenades_shown() if not MatchManager.combatants.is_empty() else null
	var wind_dir := _wind.normalized()
	var cam := get_viewport().get_camera_3d() if not _smokes.is_empty() else null
	var eye_at := cam.global_position if cam != null else Vector3(0, -9999, 0)
	var cam_fwd := -cam.global_transform.basis.z if cam != null else Vector3.ZERO
	var cover := 0.0
	var hide := _veil_now > 0.86
	var max_puffs: int = 6 if GameConfig.detail_density < 0.75 else PUFFS
	for i in range(_smokes.size() - 1, -1, -1):
		var s: Dictionary = _smokes[i]
		var puffs: Array[Dictionary] = s["puffs"]
		var centre: Vector3 = s["pos"]
		var radius: float = s["radius"]
		var gone := false
		if live is Array:
			# the host's cloud: bind to the nearest one once, then follow it
			var mine: Dictionary = {}
			for g: Dictionary in live:
				if g.get("type", "") != "smoke" or not g.get("active", false):
					continue
				if g["id"] == s["id"] or (s["id"] == -1 and (g["pos"] as Vector3).distance_to(centre - Vector3(0, 1.3, 0)) < 3.0):
					mine = g
					break
			if not mine.is_empty():
				s["id"] = mine["id"]
				centre = (mine["pos"] as Vector3) + Vector3(0, 1.3, 0)
				s["radius"] = maxf(float(mine.get("radius", radius)), 1.0)
			elif s["id"] != -1:
				gone = true
		if not (live is Array) or s["id"] == -1:
			# no host: drift down the wind here, sliding along whatever is in the way
			var step := _wind * delta
			if step.length_squared() > 0.0:
				_ray.from = centre
				_ray.to = centre + wind_dir * 1.3
				var hit := space.intersect_ray(_ray)
				if not hit.is_empty():
					var wall: Vector3 = hit["normal"]
					step -= wall * minf(step.dot(wall), 0.0)
				centre += step
			# it thins 1.6 times faster in the open than in an alley
			s["age"] += delta * lerpf(0.0, 0.6, s["open"])
		s["age"] += delta
		s["pos"] = centre
		if gone or s["age"] > float(s["life"]) - 1.6:
			s["fade"] = maxf(0.0, float(s["fade"]) - delta / 1.6)
		if s["fade"] <= 0.0:
			_smokes.remove_at(i)
			continue
		# one puff every other frame asks how far it may go before a wall (all of them in the first half second,
		# so a new cloud never starts inside a wall); the clouds take turns
		for k in (PUFFS if float(s["age"]) <= delta else (1 if (Engine.get_process_frames() + i) % 2 == 0 else 0)):
			var p: Dictionary = puffs[s["next"]]
			s["next"] = (int(s["next"]) + 1) % PUFFS
			var off: Vector3 = p["off"]
			var want := off * radius + wind_dir * minf(float(s["age"]) * 0.1, 1.2) * off.length()
			_ray.from = centre
			_ray.to = centre + want + want.normalized() * 0.9
			var hit := space.intersect_ray(_ray)
			p["free"] = 1.0 if hit.is_empty() else 0.0
			p["reach"] = want.length() if hit.is_empty() else maxf(0.0, centre.distance_to(hit["position"]) - 0.9)
			p["dir"] = want.normalized()
			s["open"] = lerpf(s["open"], p["free"], 0.06)
		var grow := smoothstep(0.0, 1.4, float(s["age"]))
		var thin: float = lerpf(1.0, 0.85, s["open"]) * float(s["fade"])
		var seen := thin * smoothstep(0.0, 0.5, float(s["age"]))
		for pi in puffs.size():
			var p: Dictionary = puffs[pi]
			var target := centre + (p.get("dir", Vector3.UP) as Vector3) * float(p["reach"]) * grow
			var at := (p["at"] as Vector3).lerp(target, minf(1.0, delta * 1.6))
			p["at"] = at
			var rim := clampf((p["off"] as Vector3).length(), 0.0, 1.0)
			var size := radius * float(p["size"]) * 1.38 * (0.35 + 0.65 * grow)
			var shade: float = p["shade"]
			var dist := at.distance_to(eye_at)
			# how deep the eye is in this puff
			cover += (1.0 - smoothstep(size * 0.22, size * 0.50, dist)) * seen
			if hide or pi >= max_puffs:
				continue
			if cam != null and (at - eye_at).dot(cam_fwd) < -size * 0.65:
				continue
			if _veil_now > 0.45 and dist < size * 0.22:
				continue
			_puffs.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * size), p["at"]))
			_puffs.set_instance_color(n, Color(shade, shade * 1.01, shade, lerpf(1.0, 0.72, rim * rim) * seen))
			_puffs.set_instance_custom_data(n, Color(float(p["rot"]) + float(s["age"]) * 0.03, float(p["rot"]) / TAU, 0, 0))
			n += 1
	_puffs.visible_instance_count = n
	# inside a cloud the screen gets one flat layer and the puffs are skipped: prevents heavy alpha overdraw
	_veil_now = move_toward(_veil_now, clampf(cover * 0.85, 0.0, 1.0), delta * 7.0)
	_veil.visible = _veil_now > 0.01
	if _veil.visible:
		var th: float = MatchManager.local_thermal()
		var veil_a := _veil_now * 0.97 * lerpf(1.0, 0.28, smoothstep(0.25, 1.0, th))
		var smoke_col := UtilityTunables.SMOKE_INSIDE.lerp(Color(0.14, 0.26, 0.30), smoothstep(0.25, 1.0, th))
		_veil.color = Color(smoke_col, veil_a)      # thinned cool teal wash when M95 .50 thermal is charged
	# a box round the clouds only, so the engine sorts them against leaves and glass by where they really are
	if n > 0:
		var box := AABB((_smokes[0]["pos"] as Vector3), Vector3.ZERO)
		for s in _smokes:
			box = box.expand((s["pos"] as Vector3) + Vector3.ONE * (float(s["radius"]) + 3.0)).expand((s["pos"] as Vector3) - Vector3.ONE * (float(s["radius"]) + 3.0))
		_puff_node.custom_aabb = box

# ------------------------------------------------------------------ dry growth and the safe area

## The map's patches of dry grass and creeper (`map.burn_zones`: `{id, min, max}`), once a map.
func set_burn_zones(zones: Array) -> void:
	_zones.clear()
	_zones_asked = true
	for z: Variant in zones:
		var lo: Variant = (z as Dictionary).get("min")
		var hi: Variant = (z as Dictionary).get("max")
		var a: Vector3 = lo if lo is Vector3 else Vector3(lo[0], lo[1], lo[2])
		var b: Vector3 = hi if hi is Vector3 else Vector3(hi[0], hi[1], hi[2])
		_zones.append(AABB(a, b - a).abs())

func _zone_at(p: Vector3) -> int:
	for i in _zones.size():
		var z := _zones[i]
		if p.x >= z.position.x and p.x <= z.end.x and p.z >= z.position.z and p.z <= z.end.z \
				and p.y >= z.position.y - 1.0 and p.y <= z.end.y + 1.0:
			return i
	return -1

## A dry patch has burned out: it stays black for the rest of the round.
func scorch_zone(index: int) -> void:
	if index < 0 or index >= _zones.size() or _zones_done.has(index):
		return
	_zones_done[index] = true
	var z := _zones[index]
	var step := maxf(1.0, sqrt(z.size.x * z.size.z / 70.0))
	var space := get_world_3d().direct_space_state
	var x := z.position.x + step * 0.5
	while x < z.end.x:
		var zz := z.position.z + step * 0.5
		while zz < z.end.z:
			if _scorch_n >= MAX_SCORCH:
				return
			var p := Vector3(x + randf_range(-0.3, 0.3) * step, z.end.y + 0.6, zz + randf_range(-0.3, 0.3) * step)
			_ray.from = p
			_ray.to = p - Vector3(0, z.size.y + 2.5, 0)
			var hit := space.intersect_ray(_ray)
			if not hit.is_empty():
				var size := step * randf_range(1.0, 1.35)
				_scorch.set_instance_transform(_scorch_n, Transform3D(Basis(Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * size,
					Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * size, Vector3.UP), (hit["position"] as Vector3) + Vector3(0, 0.026 + 0.0002 * _scorch_n, 0)))
				_scorch.set_instance_color(_scorch_n, Color.WHITE)
				_scorch.set_instance_custom_data(_scorch_n, Color(5.0, randf(), 0, 0))
				_scorch_n += 1
			zz += step
		x += step
	_scorch.visible_instance_count = _scorch_n

## The edge of the safe area as a thin wall of drifting ash. `radius <= 0` takes it away.
func safe_area(centre: Vector3, radius: float) -> void:
	_ash.visible = radius > 0.0
	if radius > 0.0:
		_ash.global_transform = Transform3D(Basis.from_scale(Vector3(radius, ASH_TALL, radius)), centre + Vector3(0, ASH_TALL * 0.5 - 1.0, 0))

func _build_ash() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 96
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	var noise := NoiseTexture2D.new()
	noise.width = 256
	noise.height = 256
	noise.seamless = true
	noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.02
	fn.fractal_octaves = 4
	noise.noise = fn
	_ash_mat = ShaderMaterial.new()
	_ash_mat.shader = ASH_SHADER
	_ash_mat.set_shader_parameter(&"noise_tex", noise)
	_ash_mat.render_priority = -4
	cyl.material = _ash_mat
	_ash = MeshInstance3D.new()
	_ash.name = "AshWall"
	_ash.mesh = cyl
	_ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ash.visible = false
	add_child(_ash)

func _update_ash(delta: float) -> void:
	if not _ash.visible:
		return
	_ash_mat.set_shader_parameter(&"now", _clock)
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	# real flakes where the wall passes near the viewer, so it has depth up close
	var centre := _ash.global_position
	var radius := _ash.scale.x
	var flat := view.global_position - centre
	flat.y = 0.0
	if absf(flat.length() - radius) > 28.0:
		return
	_ash_acc += delta * 34.0
	var base := atan2(flat.z, flat.x)
	while _ash_acc >= 1.0:
		_ash_acc -= 1.0
		var ang := base + randf_range(-1.0, 1.0) * minf(18.0 / maxf(radius, 1.0), PI)
		var p := centre + Vector3(cos(ang), 0.0, sin(ang)) * (radius + randf_range(-0.5, 0.5))
		p.y = view.global_position.y + randf_range(-1.8, 4.5)
		var g := randf_range(0.3, 0.6)
		if randf() < 0.7:
			pools.emit(FXPools.LEAF, p, _wind * 1.5 + Vector3(randf_range(-0.3, 0.3), -0.5, randf_range(-0.3, 0.3)), Color(g, g * 0.97, g * 0.93, 0.9), randf_range(0.025, 0.06))
		else:
			pools.emit(FXPools.HAZE, p, _wind + Vector3(0, -0.4, 0), Color(g, g * 0.98, g * 0.95, 0.16), randf_range(1.2, 2.4))

## Throwables and clouds to draw: the recorded ones while a killcam or replay runs, the match's otherwise.
func _grenades_shown() -> Array:
	return MatchManager.call(&"shown_grenades") if MatchManager.has_method(&"shown_grenades") else MatchManager.grenades

## Into the past and back again, and in between the clouds and fires of the recorded moment.
func _follow_playback() -> void:
	var on: bool = MatchManager.playback["active"]
	if on != _past:
		_beam.clear()
		_bullet.clear()
		_own.visible = false
		if on:
			_smokes_now = _smokes
			_smokes = []
			_bolts_now = _bolt
			_bolt = []
			_fires_now = {}
			for id: int in _fires:
				var until := _clock
				for c: Dictionary in _fires[id]["cells"]:
					until = maxf(until, c["dies"])
				_fires_now[id] = [_cells_of(_fires[id]), until]
			_white = 0.0
			_after = 0.0
			_whiteout.visible = false
		else:
			_smokes = _smokes_now
			_smokes_now = []
			_bolt = _bolts_now
			_bolts_now = []
		_fires = {}
		_fire_script.clear()
		for i in MAX_FIRES:
			_fire_lights[i].visible = false
			_fire_heat[i].visible = false
		_past = on
		if not on:
			for id: int in _fires_now:
				var left: float = float(_fires_now[id][1]) - _clock
				if left > 0.2 and not (_fires_now[id][0] as PackedVector3Array).is_empty():
					_burn(id, _fires_now[id][0], left, true)
			_fires_now = {}
		_fire_rebuild()
	if not on:
		return
	for g: Dictionary in _grenades_shown():
		if g.get("type", "") != "smoke" or not g.get("active", false):
			continue
		var known := false
		for s in _smokes:
			known = known or s["id"] == g["id"]
		if not known:
			var c := _cloud(g["pos"], maxf(float(g.get("radius", 4.8)), 1.0))
			c["id"] = g["id"]
			c["age"] = float(c["radius"]) / 3.4      # a full cloud was there already, a small one has just gone off
			_smokes.append(c)
	if not MatchManager.has_method(&"shown_fires"):
		return
	var burning: Dictionary = MatchManager.call(&"shown_fires")
	for id: int in burning:
		var f: Dictionary = burning[id]
		if not _fires.has(id) or _cells_of(_fires[id]).size() != (f["cells"] as PackedVector3Array).size():
			_burn(id, f["cells"], f["remaining"], true)
	for id: int in _fires:
		if not burning.has(id):
			_burn(id, PackedVector3Array(), 0.0, true)

static func _cells_of(f: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	for c: Dictionary in f["cells"]:
		if not c["out"]:
			out.append(c["pos"])
	return out

## What happened at the recorded moment, once more: `sig` is the match's own signal, `args` its arguments.
func _on_playback_event(sig: String, args: Array) -> void:
	match sig:
		"player_hit":
			var zone: String = args[3]
			if args[5]:
				kill_effect(args[0], args[1])
			if WeaponDB.WEAPONS.has(args[6]) and MatchManager.combatants.has(args[0]):
				blood(MatchManager.get_view_pos(args[0]) + Vector3(0, 1.62 if zone == "head" else (0.45 if zone == "leg" else 1.15), 0), args[4], "chest" if zone == "body" else zone)
		"explosion":
			if args[0] == "flash":
				flash_explode(args[1])
			elif args[0] == "smoke":
				_smoke_burst(args[1])      # the cloud itself comes with the recorded throwables
			elif str(args[0]).begins_with("molly"):
				_shatter(args[1], args[0] == "molly")
		"grenade_bounced":
			_knock(args[0], args[1], args[2])
		"bullet_landed":
			var info: Dictionary = args[3]
			if not WeaponDB.get_spec(args[1]).has("stick_sec"):
				return
			if info["hit_id"] != "":
				_stick_in(_bolt, info["hit_id"], args[2], info["dir"], info["zone"])
			elif info["stop_look"] != "":
				_stick(_bolt, args[2], info["dir"], info["stop_look"])

## What the match knows that the effects follow by themselves: bullets, wind, the safe area, burned patches.
func _follow_match() -> void:
	if MatchManager.combatants.is_empty():
		return
	# (a killcam or replay shows the rounds of that moment; whoever's eyes these are does not see their own)
	bullets(MatchManager.shown_bullets(), MatchManager.watched_id if MatchManager.watched_id != "" else MatchManager.local_id)
	var wind: Variant = MatchManager.get(&"wind")
	if wind is Vector3 and (wind as Vector3).length_squared() > 0.0001:
		set_wind(wind)
	var zone: Variant = MatchManager.get(&"safe_zone")
	if zone is Dictionary:
		safe_area(zone.get("center", Vector3.ZERO), float(zone.get("radius", 0.0)) if zone.get("active", false) else 0.0)
	if not _zones_asked and get_parent() != null:
		_zones_asked = true
		var map: Variant = MatchManager.get(&"map")
		if map != null and map.get(&"burn_zones") is Array:
			set_burn_zones(map.get(&"burn_zones"))
	var burned: Variant = MatchManager.get(&"scorched")
	if burned is Array:
		for i: int in burned:
			scorch_zone(i)

func _update_fires(delta: float) -> void:
	for i in range(_fire_script.size() - 1, -1, -1):
		var step: Dictionary = _fire_script[i]
		step["t"] -= delta
		if step["t"] <= 0.0:
			_fire_script.remove_at(i)
			fire(step["id"], step["cells"], step["left"])
	if _fires.is_empty():
		return
	_flame_mat.set_shader_parameter(&"now", _clock)
	_bed_mat.set_shader_parameter(&"now", _clock)
	var changed := false
	for id: int in _fires.keys():
		var f: Dictionary = _fires[id]
		var slot: int = f["slot"]
		var cells: Array[Dictionary] = f["cells"]
		var burning: Array[Vector3] = []
		var centre := Vector3.ZERO
		var k := 0.0
		for j in range(cells.size() - 1, -1, -1):
			var c: Dictionary = cells[j]
			if c["dies"] <= _clock:
				cells.remove_at(j)
				changed = true
				continue
			var ck := smoothstep(0.0, 0.5, _clock - float(c["born"])) * smoothstep(0.0, 0.7, float(c["dies"]) - _clock)
			k += ck
			centre += c["pos"]
			if ck > 0.5:
				burning.append(c["pos"])
		if cells.is_empty():
			if slot >= 0:
				_fire_lights[slot].visible = false
				_fire_heat[slot].visible = false
			_fires.erase(id)
			continue
		centre /= float(cells.size())
		var strength := clampf(k / 5.0, 0.0, 1.0)
		if not burning.is_empty():
			f["acc"] += delta * minf(11.0 * burning.size(), 110.0)
			while f["acc"] >= 1.0:
				f["acc"] -= 1.0
				var p := burning[randi() % burning.size()] + Vector3(randf_range(-0.7, 0.7), 0.0, randf_range(-0.7, 0.7))
				var roll := randf()
				if roll < 0.55:
					# embers drifting up out of the flames
					pools.emit(FXPools.EMBER, p + Vector3(0, randf_range(0.3, 1.2), 0), Vector3(randf_range(-0.6, 0.6), randf_range(1.2, 3.2), randf_range(-0.6, 0.6)) + _wind, Color(1.0, 0.55, 0.15, 1.0), randf_range(0.012, 0.028))
				elif roll < 0.68:
					# flecks of ash, carried up
					pools.emit(FXPools.HAZE, p + Vector3(0, randf_range(0.6, 1.4), 0), Vector3(randf_range(-0.7, 0.7), randf_range(1.6, 3.4), randf_range(-0.7, 0.7)) + _wind, Color(0.02, 0.018, 0.016, 1.0), randf_range(0.05, 0.10))
				else:
					# black smoke standing over the fire
					var dark := randf_range(0.018, 0.045)
					pools.emit(FXPools.HAZE, p + Vector3(0, randf_range(1.1, 1.9), 0), Vector3(randf_range(-0.2, 0.2), randf_range(1.1, 2.0), randf_range(-0.2, 0.2)) + _wind, Color(dark, dark * 0.95, dark * 0.9, 0.5), randf_range(0.6, 1.1))
		if slot >= 0:
			var fl := _fire_lights[slot]
			fl.global_position = centre + Vector3(0, 1.0, 0)
			# two slow beats and a fast shiver: the light on the walls is never steady
			fl.light_energy = strength * (3.0 + 1.1 * sin(_clock * 21.0) * sin(_clock * 6.7) + 0.6 * sin(_clock * 13.3) + randf_range(-0.25, 0.25))
			_fire_heat[slot].global_position = centre + Vector3(0, 1.5, 0)
			_fire_heat[slot].scale = Vector3(4.0 + 3.0 * strength, 3.6, 1.0)
			if not MatchManager.dedicated:
				_fire_heat[slot].set_instance_shader_parameter(&"strength", strength)
	if changed:
		_fire_rebuild()

## Thrown flash, smoke and molly in the air: the match moves them, this shows them.
func _update_thrown(delta: float) -> void:
	var seen := {}
	var map := MatchManager.map
	for g: Dictionary in _grenades_shown():
		if g.get("active", false):
			continue
		var id: Variant = g.get("id")
		seen[id] = true
		var node: ThrowableVisual = _thrown.get(id)
		if node == null:
			node = grenade_model(str(g.get("type", "smoke")))
			add_child(node)
			_thrown[id] = node
		var p: Vector3 = g["pos"]
		node.follow(p, map.floor_below(p) if map != null else -INF, delta, int(id), g.get("vel", Vector3.ZERO))
		if node.kind == "molly" and node.visible and randf() < UtilityTunables.TRAIL * delta:
			pools.emit(FXPools.FIRE, node.rag(), Vector3.UP * 0.6 + node.velocity * UtilityTunables.TRAIL_KEEPS, Color(1.0, 0.52, 0.15, 0.55), 0.09)
	for id: Variant in _thrown.keys():
		if not seen.has(id):
			(_thrown[id] as Node).queue_free()
			_thrown.erase(id)

func _on_grenade_bounced(id: int, pos: Vector3, speed: float) -> void:
	if not _past:
		_knock(id, pos, speed)

## A throwable strikes something: a breath of what that is made of, and sparks where the can meets a hard thing.
func _knock(id: int, pos: Vector3, speed: float) -> void:
	var node: ThrowableVisual = _thrown.get(id)
	if node != null:
		node.bounced()
	var map := MatchManager.map
	if map == null:
		return
	var under := pos.y - map.floor_below(pos)
	var at := pos - Vector3(0, under, 0)
	var n := Vector3.UP
	var look := map.floor_look(pos)
	if under > 0.35:                                        # not the floor, then: whatever stands nearest
		var reach := 0.35
		look = ""
		for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK, Vector3.UP]:
			if map.raycast(pos, d, reach):
				reach = map.hit_dist
				look = map.box_look[map.hit_box]
				at = pos + d * reach
				n = -d
	if look == "":
		return
	var s: Array = LOOKS.get(look, LOOKS["stone"])
	var col: Color = s[1]
	var k := clampf(speed / UtilityTunables.KNOCK_FULL, 0.2, 1.0)
	at += n * 0.02
	match int(s[0]):
		WATER:
			pools.burst(FXPools.DROP, ceili(9 * k), at, n, 0.5, 1.0, 1.0 + 2.6 * k, Color(0.86, 0.92, 0.95, 0.7), 0.015, 0.04)
		FOLIAGE:
			pools.burst(FXPools.LEAF, ceili(5 * k), at, n, 0.9, 0.6, 0.8 + 1.4 * k, col, 0.03, 0.06)
		CLOTH, METAL, GLASS:
			pools.burst(FXPools.DUST, 1, at, n, 0.6, 0.3, 0.8, Color(0.6, 0.58, 0.54, 0.22), 0.06, 0.11)
		_:
			pools.burst(FXPools.DUST, ceili(4 * k), at, n, 0.8, 0.3, 0.5 + 1.3 * k, Color(col.r, col.g, col.b, 0.25 + 0.2 * k), 0.07, 0.15)
			pools.burst(FXPools.CHUNK, ceili(5 * k), at, n, 0.9, 0.8, 1.0 + 2.2 * k, col.darkened(0.15), 0.006, 0.016)
	if speed > 3.0 and int(s[0]) in [MASONRY, CERAMIC, METAL] and (node == null or node.kind != "molly"):
		pools.burst(FXPools.SPARK, ceili((10 if int(s[0]) == METAL else 4) * k), at, n, 0.9, 1.5, 2.0 + 4.0 * k, Color(1.0, 0.78, 0.42, 1.0), 0.014, 0.03)

func _build_shards() -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.16, 0.42, 0.32, 0.80)
	glass.metallic = 0.35
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.roughness = 0.06
	glass.metallic_specular = 0.9
	var piece := PrismMesh.new()                            # three-cornered and flat, once it is scaled
	piece.size = Vector3.ONE
	piece.material = glass
	_shards = _multimesh(piece, MAX_SHARDS, "Shards")

## A bottle bursts: its glass flies on the way it came, the fuel is thrown out round it and burns at once (`alight`).
## The bottle itself is gone from this moment, also where the match's word that it is comes a little later.
func _shatter(pos: Vector3, alight: bool) -> void:
	var on := Vector3.ZERO
	var bottle: ThrowableVisual = null
	for t: ThrowableVisual in _thrown.values():
		if t.kind == "molly" and t.visible and t.global_position.distance_to(pos) < (1.5 if bottle == null else bottle.global_position.distance_to(pos)):
			bottle = t
	if bottle != null:
		on = Vector3(bottle.velocity.x, 0.0, bottle.velocity.z) * 0.22
		bottle.hide()
	var up := pos + Vector3(0, 0.05, 0)
	for i in UtilityTunables.SHARDS if GameConfig.graphics_quality != "low" else UtilityTunables.SHARDS_LOW:
		if _shard.size() >= MAX_SHARDS:
			_shard.pop_front()
		var a := randf() * TAU
		var v := Vector3(cos(a), randf_range(0.3, 1.5), sin(a)) * randf_range(0.8, 3.4) + on
		var wide := lerpf(UtilityTunables.SHARD_SIZE.x, UtilityTunables.SHARD_SIZE.y, pow(randf(), 1.6))
		_shard.append({"p": up + v * 0.012, "v": v, "spin": Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 26.0,
			"rot": Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), "size": Vector3(wide, wide * randf_range(0.5, 1.0), 0.0035),
			"life": UtilityTunables.SHARD_LIFE * randf_range(0.7, 1.0), "rest": false, "rung": true})
	var drop := UtilityTunables.DROP_SIZE
	pools.burst(FXPools.DROP, UtilityTunables.SPLASH, up, Vector3.UP, 1.8, 1.4, 5.2, Color(0.74, 0.40, 0.09, 0.9), drop.x, drop.y)
	if alight:
		pools.burst(FXPools.SPARK, UtilityTunables.SPLASH, up, Vector3.UP, 1.8, 1.8, 6.0, Color(1.0, 0.50, 0.14, 1.0), drop.x, drop.y)
		pools.burst(FXPools.FIRE, 14, up + on * 0.05, Vector3.UP, 2.0, 0.8, 3.6, Color(1.0, 0.62, 0.22, 0.85), 0.16, 0.36, 0.12)
	else:
		pools.burst(FXPools.HAZE, 3, up, Vector3.UP, 1.0, 0.3, 1.0, Color(0.7, 0.7, 0.68, 0.25), 0.25, 0.5)

func _update_shards(delta: float) -> void:
	if _shard.is_empty():
		return
	for i in range(_shard.size() - 1, -1, -1):
		if not _tumble(_shard[i], delta, 0.003, ""):
			_shard.remove_at(i)
	for i in _shard.size():
		var c := _shard[i]
		_shards.set_instance_transform(i, Transform3D((c["rot"] as Basis) * Basis.from_scale((c["size"] as Vector3) * minf(1.0, float(c["life"]) * 5.0)), c["p"]))
	_shards.visible_instance_count = _shard.size()

func _update_bomb(delta: float) -> void:
	if not is_instance_valid(_bomb_node) or _bomb_light == null:
		return
	# the lamp fires with the beep: same clock as the sound, whichever build of the match is running
	var fast := false
	var accum: Variant = MatchManager.get(&"_bomb_beep_accum")
	var bomb: Variant = MatchManager.get(&"bomb")
	if accum != null:
		if float(accum) < _bomb_last_accum:
			_bomb_pulse = 1.0
		_bomb_last_accum = float(accum)
		fast = float(MatchManager.get(&"bomb_timer")) < 10.0
	elif bomb is Dictionary:
		var fuse := float((bomb as Dictionary).get("fuse", 40.0))
		fast = fuse < 10.0
		_bomb_last_accum -= delta
		if _bomb_last_accum <= 0.0:
			_bomb_last_accum = clampf(fuse / 40.0, 0.12, 1.0)
			_bomb_pulse = 1.0
	_bomb_pulse = maxf(0.0, _bomb_pulse - delta * (9.0 if fast else 5.0))
	_bomb_light.light_energy = 0.15 + 5.5 * _bomb_pulse
	(_bomb_lamp.material_override as StandardMaterial3D).emission_energy_multiplier = 0.3 + 9.0 * _bomb_pulse

func _update_streaks(delta: float) -> void:
	for i in range(_streaks.size() - 1, -1, -1):
		var s: Dictionary = _streaks[i]
		s["age"] += delta
		var node: Node3D = s["node"]
		var age: float = s["age"]
		var life: float = s["life"]
		if age > life or not is_instance_valid(node):
			_park(s)
			_streaks.remove_at(i)
			continue
		var base: Vector3 = s["pos"]
		var rise := smoothstep(0.0, 1.2, age) * (1.0 - smoothstep(life - 1.0, life, age))
		match s["id"]:
			"kite":
				# circles high over the arena center, never dipping to street level or marking the caller's ground position
				var a := age * 0.9
				node.global_position = Vector3(cos(a) * 20.0, maxf(base.y, 0.0) + 28.0 + 6.0 * rise, sin(a) * 20.0)
				node.rotation = Vector3(0.0, -a, 0.35)
				s["pulse"] += delta
				if s["pulse"] > 1.5:
					s["pulse"] = 0.0
					_ring(node.global_position, 18.0)
			"eyrie":
				node.global_position = base + Vector3(0, 2.2 + 9.0 * rise + sin(age * 2.0) * 0.15, 0)
				node.rotation.y = age * 1.4
				s["pulse"] += delta
				if s["pulse"] > 1.0:
					s["pulse"] = 0.0
					_ring(node.global_position, 16.0)
			"emp":
				node.global_position = Vector3(base.x, maxf(base.y, 0.0) + 20.0 + 8.0 * rise + sin(age * 2.4) * 0.2, base.z)
				node.rotation.y = age * 2.2
				s["pulse"] += delta
				if s["pulse"] > 1.8:
					s["pulse"] = 0.0
					_ring(node.global_position, 22.0)
			_:
				node.global_position = base + Vector3(0, 2.4 + 0.2 * sin(age * 3.0), 0)
				node.rotation.y = age * 3.0
				node.scale = Vector3.ONE * rise

# ------------------------------------------------------------------ pooled meshes

func _build_beams() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# a strip along Z (-0.5 tail .. +0.5 head), X is turned to the camera in the shader
	var pts := [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.add_vertex(pts[i])
	var noise := NoiseTexture2D.new()
	noise.width = 128
	noise.height = 128
	noise.seamless = true
	noise.noise = FastNoiseLite.new()
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	mat.set_shader_parameter(&"noise_tex", noise)
	st.set_material(mat)
	_beams = _multimesh(st.commit(), MAX_BEAMS, "Beams")

func _build_marks() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	var mat := ShaderMaterial.new()
	mat.shader = MARK_SHADER
	mat.render_priority = -9            # under smoke and fire, whatever the sort order says
	quad.material = mat
	_marks = _multimesh(quad, MAX_MARKS, "Marks")

func _build_casings() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.0055
	cyl.bottom_radius = 0.006
	cyl.height = 0.05
	cyl.radial_segments = 6
	cyl.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.6, 0.26)
	mat.metallic = 0.9
	mat.roughness = 0.32
	cyl.material = mat
	_casings = _multimesh(cyl, MAX_CASINGS, "Casings")

func _build_bolts() -> void:
	var bow := WeaponDB.get_world_model("virote")
	_bolts = _multimesh((bow.find_child("part_bolt_arrow", true, false) as MeshInstance3D).mesh, MAX_BOLTS + MAX_FLYING, "Bolts")
	bow.free()

func _multimesh(mesh: Mesh, count: int, node_name: String) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-400, -50, -400), Vector3(800, 200, 800))
	add_child(mi)
	return mm

func _update_beams(delta: float) -> void:
	var n := 0
	for i in range(_beam.size() - 1, -1, -1):
		var b: Dictionary = _beam[i]
		b["t"] += delta
		var flight: float = float(b["dist"]) / float(b["speed"])
		if (b["kind"] == 0 and b["t"] > flight + 0.03) or (b["kind"] == 1 and b["t"] > flight + 1.7):
			_beam.remove_at(i)
	for b in _beam:
		var t: float = b["t"]
		var dist: float = b["dist"]
		var dir: Vector3 = b["dir"]
		var a: Vector3 = b["a"]
		var head := minf(t * float(b["speed"]), dist)
		var tail: float
		var alpha := 1.0
		var width: float = b["w"]
		if b["kind"] == 0:
			# a streak a few metres long behind the round; it shortens into the target
			tail = maxf(0.0, minf(t * float(b["speed"]) - maxf(float(b["speed"]) * 0.014, 6.0), dist))
			if tail >= head:
				continue
		else:
			tail = 0.0
			var after := maxf(0.0, t - dist / float(b["speed"]))
			alpha = 1.0 - after / 1.7
			width = float(b["w"]) + after * 0.07
		var mid := a + dir * (head + tail) * 0.5
		var x := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		_beams.set_instance_transform(n, Transform3D(Basis(x, dir.cross(x), dir * (head - tail)), mid))
		_beams.set_instance_color(n, b["col"])
		_beams.set_instance_custom_data(n, Color(width, alpha, float(b["kind"]), t))
		n += 1
	for e: Dictionary in _bullet.values():
		if n + 2 > MAX_BEAMS:
			break
		var vel: Vector3 = e["vel"]
		var speed := vel.length()
		if speed < 1.0:
			continue
		var dir := vel / speed
		var start: Vector3 = e["start"]
		# between two steps of the match the round keeps flying
		var head: Vector3 = (e["pos"] as Vector3) + vel * minf(_clock - float(e["seen"]), 0.034)
		var run := head.distance_to(start)
		if run < 0.6:
			continue
		var x := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		if not e["mine"]:
			var length := minf(run, clampf(speed * 0.011, 4.0, 9.0) if not e["bolt"] else 1.6)
			_beams.set_instance_transform(n, Transform3D(Basis(x, dir.cross(x), dir * length), head - dir * length * 0.5))
			_beams.set_instance_color(n, e["col"])
			_beams.set_instance_custom_data(n, Color(0.11, 1.3 if not e["bolt"] else 0.5, 0.0, 0.0))      # shorter and fainter than a hitscan tracer
			n += 1
		if e["vapour"]:
			var along := start.direction_to(head)
			var vx := along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
			_beams.set_instance_transform(n, Transform3D(Basis(vx, along.cross(vx), along * run), (start + head) * 0.5))
			_beams.set_instance_color(n, e["air"])
			_beams.set_instance_custom_data(n, Color(0.2, 1.6, 1.0, 0.0))
			n += 1
	_beams.visible_instance_count = n

func _update_casings(delta: float) -> void:
	if _casing.is_empty() and _dropped.is_empty():
		_casings.visible_instance_count = 0
		return
	for i in range(_casing.size() - 1, -1, -1):
		if not _tumble(_casing[i], delta, 0.008, "shell"):
			_casing.remove_at(i)
	for i in _casing.size():
		_casings.set_instance_transform(i, Transform3D(_casing[i]["rot"], _casing[i]["p"]))
		_casings.set_instance_color(i, Color.WHITE)
	_casings.visible_instance_count = _casing.size()
	for i in range(_dropped.size() - 1, -1, -1):
		var node: Node3D = _dropped[i]["node"]
		if _tumble(_dropped[i], delta, 0.015, ""):
			node.global_transform = Transform3D(_dropped[i]["rot"], _dropped[i]["p"])
		else:
			node.queue_free()
			_dropped.remove_at(i)

## One thing falling, bouncing and coming to lie `thick` off the ground; false when it is time for it to go.
func _tumble(c: Dictionary, delta: float, thick: float, sound: String) -> bool:
	c["life"] -= delta
	if c["life"] <= 0.0:
		return false
	if c["rest"]:
		return true
	var v: Vector3 = c["v"]
	v.y -= 16.0 * delta
	var p: Vector3 = c["p"]
	var nxt := p + v * delta
	_ray.from = p
	_ray.to = nxt + v.normalized() * 0.01
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if not hit.is_empty():
		var nrm: Vector3 = hit["normal"]
		v = v.bounce(nrm) * 0.42
		c["spin"] = (c["spin"] as Vector3) * 0.5
		nxt = (hit["position"] as Vector3) + nrm * thick
		if not c["rung"]:
			c["rung"] = true
			if sound != "":      # ponytail: no recording of a magazine hitting the ground yet
				AudioManager.play_3d(sound, nxt, -8.0, 18.0)
		if v.length() < 0.5:
			c["rest"] = true
			# lie flat
			var size := (c["rot"] as Basis).get_scale()
			c["rot"] = Basis(Vector3(1, 0, 0), PI * 0.5).rotated(Vector3.UP, randf() * TAU) if not c.has("node") else Basis(Vector3(0, 0, 1), PI * 0.5).rotated(Vector3.UP, randf() * TAU).scaled(size)
	else:
		var spin: Vector3 = c["spin"]
		if spin.length_squared() > 0.01:
			c["rot"] = (c["rot"] as Basis).rotated(spin.normalized(), spin.length() * delta)
	c["v"] = v
	c["p"] = nxt
	return true

func _build_whiteout() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_whiteout = ColorRect.new()
	_whiteout.set_anchors_preset(Control.PRESET_FULL_RECT)
	_whiteout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = WHITEOUT_SHADER
	_whiteout.material = m
	_whiteout.visible = false
	layer.add_child(_whiteout)
	_veil = ColorRect.new()
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.visible = false
	var vm := ShaderMaterial.new()
	vm.shader = VEIL_SHADER
	_veil.material = vm
	layer.add_child(_veil)
	layer.move_child(_veil, 0)
