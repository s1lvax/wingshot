extends Node3D
## Every move of a body as a strip of frames at fixed time steps, played by the real match rules on a flat stage with a
## half-metre grid: weight, sliding feet and jolts show in motion, not in a still. Prints how far the feet slide while
## they are down and the hardest jolt of any joint; headless it prints only that.
##   scripts/chars/tools/offscreen.sh godot --path . --fixed-fps 60 res://scripts/chars/dev/move_strips.tscn -- --out <dir> [--only run,stop] [--weapon merlin]
##   ... --far 60      the numbers of a body seen from this many metres further away, which is posed less often
##   ... -- --out <dir> --takes res://assets/models/characters/moves_ual1.glb     the bare clips of a file on Veto, before anything is done to them

const TILE := Vector2i(176, 240)
const COLS := 10
const ROWS := 6
const T := 1.0 / 60.0
const JOINTS: Array[StringName] = [&"Hips", &"Spine", &"UpperChest", &"Head", &"LeftUpperArm", &"LeftLowerArm", &"LeftHand", &"RightUpperArm",
	&"RightLowerArm", &"RightHand", &"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"RightUpperLeg", &"RightLowerLeg", &"RightFoot"]

const FRONT := [25.0, 4.8, 1.0, 30.0]     # where the camera stands: degrees from the face toward the right arm, metres, looks at this height, lens
const SIDE := [90.0, 4.8, 1.0, 30.0]
const WIDE := [90.0, 5.6, 1.1, 32.0, 0.8]     # and how much of the height it follows
const HANDS := [48.0, 2.5, 1.32, 26.0]
const LEFT := [-38.0, 2.5, 1.28, 26.0]     # the side of the bolts and the magazines
const LOW := [55.0, 3.6, 0.7, 30.0]
const FALL := [60.0, 5.6, 0.75, 32.0, 0.8]

const W := {"forward": 1.0}
const RUN := {"forward": 1.0, "sprint": true}

var kit: RefCounted
var mm: Node
var body: BotController
var fx: FXManager
var view: SubViewport
var cam: Camera3D
var label: Label
var out := ""
var weapon := "peregrine"
var sheet: Image
var row := 0
var sheet_no := 0
var group := ""
var walls: Array[Node] = []
# what the feet and joints did during one move
var _toes := [[], []]
var _turn := {}
var _last := {}
var _jolt := [0.0, "", 0.0]
var far := 0.0
var trace := false          # --trace: what each foot does, frame by frame
var _heads: Array = []      # eyes above the player's feet, and how far ahead of them (along the aim)
var _knee := INF            # lowest a knee came
var _skin := INF            # lowest point of the skin over the floor under the player
var _skin_of := {}          # mesh, binds, points of the coarsest body
var _now := 0.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var only: Array = []
	var takes: Array = []
	for i in args.size() - 1:
		match args[i]:
			"--out": out = args[i + 1]
			"--only": only = Array(args[i + 1].split(","))
			"--weapon": weapon = args[i + 1]
			"--far": far = float(args[i + 1])
			"--takes": takes = Array(args[i + 1].split(","))
	trace = "--trace" in args
	kit = load("res://tests/match_kit.gd").new()
	kit.tree = get_tree()
	_stage()
	if DisplayServer.get_name() == "headless":
		out = ""
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	for path: String in takes:
		await _play_takes(path, only)
	for m: Array in (_moves() if takes.is_empty() else []):
		if only.is_empty() or only.any(func(o: String) -> bool: return str(m[0]).contains(o)):
			await _play(m)
	_save_sheet()
	print("STRIPS_DONE %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	get_tree().quit()

## [name, camera, first frame at, gap, [[time, keys held from then on, or a Callable]], optional start [position, map boxes]]
func _moves() -> Array:
	var turn := func(from: float, to: float, sec: float) -> Callable:
		return func(t: float) -> Dictionary: return {"yaw": lerpf(from, to, clampf(t / sec, 0.0, 1.0))}
	var hurt := func(dir: Vector3, zone: String, amount: int, by: String) -> Callable:
		return func(_t: float) -> Variant:
			mm._apply_damage("d", "a", amount, by, {}, mm.combatants["a"]["pos"] - dir * 20.0 + Vector3(0, 1.4, 0), zone, dir)
			return null
	var gun := func(id: String) -> Callable:
		return func(_t: float) -> Variant:
			mm.give_weapon("a", id)
			mm.combatants["a"]["ammo"] = mini(2, int(WeaponDB.get_spec(id)["mag_size"]))
			mm.combatants["a"]["reserve"] = 20
			return null
	var bomb := func(_t: float) -> Variant:
		mm.combatants["a"]["has_bomb"] = true
		return null
	var up := func(h: float) -> Callable:
		return func(_t: float) -> Variant:
			mm.get_body("a").reset(mm.combatants["a"]["pos"] + Vector3(0, h, 0))
			return null
	var both := func(a: Dictionary, b: Dictionary) -> Dictionary:
		var o := a.duplicate()
		o.merge(b, true)
		return o
	var stairs := func(up: bool) -> Array:      # 17 cm by 30 cm, as in the town
		var boxes := []
		for k in 14:
			var z := 3.0 - 0.3 * k
			boxes.append([Vector3(-2, 0, z - 0.3), Vector3(2, 0.17 * (k + 1) if up else 2.55 - 0.17 * (k + 1), z)])
		boxes.append([Vector3(-2, 0, -20), Vector3(2, 0.17 * 14, -1.2)] if up else [Vector3(-2, 0, 3), Vector3(2, 2.55, 20)])
		return boxes
	var list := [
		["idle", SIDE, 0.0, 0.4, []],
		["turn_flick_90", FRONT, 0.0, 0.08, [[0.05, turn.call(0.0, PI * 0.5, 0.12)]]],
		["turn_slow_180", FRONT, 0.0, 0.2, [[0.05, turn.call(0.0, PI, 1.6)]]],
		["walk_start", SIDE, 0.0, 0.05, [[0.05, W]]],
		["walk_cycle", SIDE, 1.0, 0.06, [[0.0, W]]],
		["walk_stop", SIDE, 0.95, 0.06, [[0.0, W], [1.0, {}]]],
		["sprint_start", SIDE, 0.0, 0.06, [[0.05, RUN]]],
		["sprint_cycle", SIDE, 1.2, 0.05, [[0.0, RUN]]],
		["sprint_stop", SIDE, 1.15, 0.07, [[0.0, RUN], [1.2, {}]]],
		["reverse", SIDE, 0.75, 0.06, [[0.0, W], [0.8, {"forward": -1.0}]]],
		["back_cycle", SIDE, 1.0, 0.06, [[0.0, {"forward": -1.0}]]],
		["strafe_left", FRONT, 1.0, 0.06, [[0.0, {"right": -1.0}]]],
		["strafe_right", FRONT, 1.0, 0.06, [[0.0, {"right": 1.0}]]],
		["strafe_switch", FRONT, 0.75, 0.06, [[0.0, {"right": 1.0}], [0.8, {"right": -1.0}]]],
		["diagonal", FRONT, 1.0, 0.06, [[0.0, {"forward": 1.0, "right": 1.0}]]],
		["aimed_walk", SIDE, 1.0, 0.07, [[0.0, {"forward": 1.0, "ads": true}]]],
		["aimed_strafe", FRONT, 1.0, 0.07, [[0.0, {"right": 1.0, "ads": true}]]],
		["stairs_up", [90.0, 5.2, 1.0, 32.0, 1.0], 1.0, 0.07, [[0.0, W]], [Vector3(0, 0, 6), stairs.call(true)]],
		["stairs_down", [90.0, 5.2, 1.0, 32.0, 1.0], 1.0, 0.07, [[0.0, W]], [Vector3(0, 2.55, 6), stairs.call(false)]],
		["crouch_down_up", SIDE, 0.0, 0.1, [[0.05, {"crouch": true}], [0.55, {}]]],
		["crouch_walk", SIDE, 1.0, 0.07, [[0.0, {"crouch": true, "forward": 1.0}]]],
		["crouch_strafe", FRONT, 1.0, 0.07, [[0.0, {"crouch": true, "right": 1.0}]]],
		["crouch_back", SIDE, 1.0, 0.07, [[0.0, {"crouch": true, "forward": -1.0}]]],
		["jump_standing", WIDE, 0.0, 0.08, [[0.05, {"jump": true, "jump_pressed": true}]]],
		["jump_running", WIDE, 0.95, 0.08, [[0.0, RUN], [1.0, both.call(RUN, {"jump": true, "jump_pressed": true})]]],
		["land_hard", WIDE, 0.55, 0.06, [[0.0, up.call(7.0)]]],
		["jump_back", WIDE, 0.95, 0.08, [[0.0, {"forward": -1.0}], [1.0, {"forward": -1.0, "jump": true, "jump_pressed": true}]]],
		["jump_strafe", [25.0, 5.6, 1.1, 32.0, 0.8], 0.95, 0.08, [[0.0, {"right": 1.0}], [1.0, {"right": 1.0, "jump": true, "jump_pressed": true}]]],
		["jump_crouched", WIDE, 0.0, 0.08, [[0.05, {"jump": true, "jump_pressed": true}], [0.15, {"crouch": true}]]],
		["step_down", WIDE, 0.55, 0.06, [[0.0, W]], [Vector3(0, 0.45, 6), [[Vector3(-3, 0, 3), Vector3(3, 0.45, 12)]]]],
		["slide", SIDE, 0.95, 0.1, [[0.0, RUN], [1.0, both.call(RUN, {"crouch": true, "crouch_pressed": true})], [1.75, RUN]]],
		["slide_jump", WIDE, 0.95, 0.09, [[0.0, RUN], [1.0, both.call(RUN, {"crouch": true, "crouch_pressed": true})], [1.4, both.call(RUN, {"jump": true, "jump_pressed": true})]]],
		["slide_look_aside", SIDE, 0.95, 0.09, [[0.0, RUN], [1.0, both.call(RUN, {"crouch": true, "crouch_pressed": true})], [1.1, func(t: float) -> Dictionary:
			var y := minf(t / 0.3, 1.0) * PI * 0.5
			return {"yaw": y, "forward": cos(y), "right": sin(y), "crouch": true}]]],
		["wallrun_right", [-20.0, 5.6, 1.2, 32.0], 1.0, 0.09, [[0.0, RUN], [1.0, both.call(RUN, {"jump": true, "jump_pressed": true})], [1.1, RUN]], [Vector3(0.03, 0, 60), [[Vector3(0.5, 0, -80), Vector3(1.5, 9, 80)]]]],
		["wallrun_left", [20.0, 5.6, 1.2, 32.0], 1.0, 0.09, [[0.0, RUN], [1.0, both.call(RUN, {"jump": true, "jump_pressed": true})], [1.1, RUN]], [Vector3(-0.03, 0, 60), [[Vector3(-1.5, 0, -80), Vector3(-0.5, 9, 80)]]]],
		["boost", WIDE, 0.95, 0.09, [[0.0, RUN], [1.0, both.call(RUN, {"jump": true, "jump_pressed": true})], [1.1, RUN], [1.25, both.call(RUN, {"jump": true, "jump_pressed": true})]]],
		["mantle", [90.0, 5.6, 1.1, 32.0, 0.9], 0.9, 0.06, [[0.0, W], [0.75, both.call(W, {"jump": true, "jump_pressed": true})]], [Vector3(0, 0, 6), [[Vector3(-1, 0, -14), Vector3(1, 2.2, 1.5)]]]],
		["throw", HANDS, 0.0, 0.07, [[0.05, {"throw_grenade": "flash"}], [0.3, {"fire": true, "fire_pressed": true}], [0.45, {}]]],
		["plant_down", LOW, 0.1, 0.13, [[0.05, bomb], [0.1, {"interact": true}]], [Vector3.ZERO, []]],
		["plant_up", LOW, 3.1, 0.13, [[0.05, bomb], [0.1, {"interact": true}], [3.4, {}]], [Vector3.ZERO, []]],
		["defuse_looking_aside", LOW, 0.1, 0.16, [[0.05, func(_t: float) -> Variant:
			mm.combatants["a"]["team"] = "defense"
			mm.phase = "bomb_planted"
			mm.bomb = {"status": "planted", "pos": Vector3(-0.45, 0.08, -0.35), "carrier_id": "", "site": "A", "fuse": 40.0, "fuse_total": 40.0, "defuse_progress": 0.0, "defuser_id": ""}
			mm.bomb_state_changed.emit("planted", mm.bomb["pos"], "A", 40.0)
			return null], [0.1, {"interact": true}], [0.7, func(t: float) -> Dictionary: return {"interact": true, "yaw": -minf(t / 0.4, 1.0) * 1.2}]], [Vector3.ZERO, []]],
		["switch_to_knife", HANDS, 0.0, 0.06, [[0.05, {"select_slot": "melee"}]]],
		["switch_to_shrike", HANDS, 0.1, 0.06, [[0.05, {"select_slot": "secondary"}]]],
		["switch_to_rifle", HANDS, 0.75, 0.07, [[0.0, {"select_slot": "melee"}], [0.8, {"select_slot": "primary"}]]],
		["knife_sprint", SIDE, 1.2, 0.05, [[0.0, {"select_slot": "melee"}], [0.1, RUN]]],
		["knife_light", HANDS, 0.75, 0.06, [[0.0, {"select_slot": "melee"}], [0.8, {"fire": true, "fire_pressed": true}], [0.9, {}]]],
		["shrike_fan", LEFT, 1.42, 0.085, [[0.0, gun.call("shrike")], [0.01, func(_t: float) -> Variant:
			mm.combatants["a"]["ammo"] = 6
			return null], [0.5, {"fire": true, "fire_pressed": true}], [0.55, {}], [1.4, {"fire": true, "fire_pressed": true}], [1.45, {}]]],
		["bolts_stuck", [35.0, 4.6, 1.0, 32.0], 0.12, 0.25, [[0.1, func(_t: float) -> Variant:
			var at: Vector3 = mm.combatants["a"]["pos"]
			for b: Array in [[Vector3(-0.9, 1.5, 0.9), Vector3(0.1, -0.1, 1)], [Vector3(0.8, 1.2, 0.9), Vector3(-0.3, 0.05, 1)], [Vector3(0.75, 0.5, 0.9), Vector3(0.2, -0.2, 1)]]:
				fx.stick_bolt(at + (b[0] as Vector3), b[1], Vector3(0, 0, -1), "plaster")
			fx.stick_bolt(at + Vector3(0.9, 0.0, 0.2), Vector3(0.3, -1, 0.6), Vector3.UP, "dirt")
			for b: Array in [["body", Vector3(0.1, 1.25, -0.2)], ["arm", Vector3(0.25, 1.2, -0.2)], ["leg", Vector3(-0.1, 0.5, -0.2)]]:
				mm.bullet_landed.emit("d", "virote", at + (b[1] as Vector3), {"hit_id": "a", "zone": b[0], "dir": Vector3(0.15, -0.05, 1).normalized(), "stop_look": "", "stop_normal": Vector3.ZERO, "walls": []})
			return null], [0.4, {"right": 1.0}], [0.8, {}], [1.2, hurt.call(Vector3(0, 0, 1), "chest", 500, "virote")]], [Vector3.ZERO, [[Vector3(-3, 0, 0.9), Vector3(3, 3, 1.3)]]]],
		["knife_heavy", HANDS, 0.75, 0.07, [[0.0, {"select_slot": "melee"}], [0.8, {"ads": true}], [0.9, {}]]],
	]
	list.append(["fagulha_rail", LEFT, 0.55, 0.145, [[0.0, gun.call("fagulha")], [0.6, {"fire": true, "fire_pressed": true}], [0.65, {"fire": true}], [1.3, {}]]])
	for id: String in WeaponDB.WEAPONS:
		if id == "knife":
			continue
		var spec: Dictionary = WeaponDB.get_spec(id)
		list.append(["%s_tour" % id, [70.0, 4.4, 1.0, 30.0], 0.45, 0.24, [[0.0, gun.call(id)], [0.55, W], [1.0, RUN], [1.9, {"ads": true}], [2.6, {"crouch": true}]]])
		list.append(["%s_shot" % id, LEFT, 1.15, maxf(float(spec["cycle_time"]) / 9.0, 0.05), [[0.0, gun.call(id)], [0.5, {"ads": true}], [1.2, {"ads": true, "fire": true, "fire_pressed": true}], [1.25, {"ads": true}]]])
		if id != "virote":      # (a crossbow is loaded again after every shot: virote_last)
			list.append(["%s_reload" % id, LEFT, 0.55, float(spec["reload_time"]) / 9.0, [[0.0, gun.call(id)], [0.6, {"reload": true}], [0.7, {}]]])
		list.append(["%s_last" % id, LEFT, 0.65 + float(spec["cycle_time"]) * 0.4, (float(spec["cycle_time"]) * 0.6 + float(spec["reload_time"])) / 9.0, [[0.0, gun.call(id)], [0.01, func(_t: float) -> Variant:
			mm.combatants["a"]["ammo"] = 1
			return null], [0.6, {"fire": true, "fire_pressed": true}], [0.65, {}], [0.7 + float(spec["cycle_time"]), {"reload": true}], [0.8 + float(spec["cycle_time"]), {}]]])
	var ahead := Vector3(0, 0, 1)      # the body looks down -Z, so a shot from the front travels +Z
	for h: Array in [["chest_front", ahead, "chest"], ["chest_back", -ahead, "chest"], ["chest_left", Vector3(1, 0, 0), "chest"], ["head_front", ahead, "head"], ["leg_front", ahead, "leg"], ["arm_right", Vector3(-1, 0, 0), "arm"]]:
		list.append(["hit_" + str(h[0]), [40.0, 3.6, 1.1, 32.0], 0.28, 0.045, [[0.3, hurt.call(h[1], h[2], 70, "peregrine")]]])
	for d: Array in [["chest_front", ahead, "chest", "peregrine", {}], ["chest_back", -ahead, "chest", "merlin", {}], ["chest_left", Vector3(1, 0, 0), "chest", "kestrel", {}],
			["head_front", ahead, "head", "peregrine", {}], ["stomach_shrike", ahead, "stomach", "shrike", {}], ["leg", ahead, "leg", "merlin", {}], ["heavy_front", ahead, "chest", "harrier", {}],
			["running_front", ahead, "chest", "peregrine", RUN], ["running_back", -ahead, "chest", "peregrine", RUN], ["crouched", ahead, "chest", "peregrine", {"crouch": true}], ["knife_back", -ahead, "chest", "knife", {}]]:
		list.append(["death_" + str(d[0]), FALL, 0.95, 0.17, [[0.0, d[4]], [1.0, hurt.call(d[1], d[2], 500, d[3])]]])
	return list

# ------------------------------------------------------------------ stage

func _stage() -> void:
	var ground := StaticBody3D.new()
	ground.set_meta("look", "concrete")
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(400, 1, 400)
	cs.shape = bx
	cs.position.y = -0.5
	ground.add_child(cs)
	add_child(ground)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	mi.mesh = pm
	mi.material_override = _grid_material()
	add_child(mi)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 38, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.3
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.66, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.88)
	env.environment.ambient_light_energy = 0.9
	add_child(env)
	view = SubViewport.new()
	view.size = TILE * 2
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	cam = Camera3D.new()
	cam.near = 0.05
	view.add_child(cam)
	label = Label.new()
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	view.add_child(label)
	fx = FXManager.new()
	add_child(fx)
	MatchManager.bomb_state_changed.connect(func(state: String, at: Vector3, _site: String, _left: float) -> void: fx.update_bomb_visual(state, at))
	# bodies pick their level of detail by the window's camera
	var near := Camera3D.new()
	near.name = "Near"
	add_child(near)
	near.make_current()
	get_viewport().disable_3d = true

static func _grid_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float line(float v, float every, float wide) { float d = abs(fract(v / every + 0.5) - 0.5) * every; return 1.0 - smoothstep(wide, wide + 0.012, d); }
void fragment() {
	vec2 p = abs(NORMAL.y) > -1.0 ? wp.xz : wp.xz;
	float l = max(line(p.x, 0.5, 0.006), line(p.y, 0.5, 0.006)) * 0.35;
	l = max(l, max(line(p.x, 1.0, 0.012), line(p.y, 1.0, 0.012)) * 0.75);
	float check = mod(floor(p.x) + floor(p.y), 2.0) * 0.06;
	ALBEDO = mix(vec3(0.42 + check), vec3(0.12), l);
	ROUGHNESS = 0.9;
}"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func _wall(mn: Vector3, mx: Vector3) -> void:
	mm.map.add_box(mn, mx, mx.y - mn.y > 2.6)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = mx - mn
	cs.shape = bx
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = mx - mn
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.47, 0.42)
	mat.albedo_color.a = 1.0
	mi.material_override = mat
	sb.add_child(mi)
	add_child(sb)
	sb.global_position = (mn + mx) * 0.5
	walls.append(sb)

# ------------------------------------------------------------------ one move

func _play(m: Array) -> void:
	kit._setup("snd", {"buy_time": 0.1, "round_time": 100.0}, [["a", "attack"], ["d", "defense"]])
	mm = kit.mm
	kit._arena()
	for w in walls:
		w.queue_free()
	walls.clear()
	var start := Vector3(12, 0, 12)
	if m.size() > 5:
		start = m[5][0]
		for w: Array in m[5][1]:
			_wall(w[0], w[1])
	kit._to_live()
	kit._place("a", start)
	kit._place("d", Vector3(60, 0, 60))
	var c: Dictionary = mm.combatants["a"]
	mm.give_weapon("a", weapon)
	c["ammo"] = 4
	c["reserve"] = 20
	c["flashes"] = 2
	body = BotController.new()
	body.setup("a", "attack")
	add_child(body)
	var sk: Skeleton3D = body.avatar._skeleton
	kit._press("a", {})
	for i in 30:
		kit._step()
		await get_tree().process_frame
	sk.skeleton_updated.connect(_watch)
	_toes = [[], []]
	_turn = {}
	_last = {}
	_jolt = [0.0, "", 0.0]
	_heads = []
	_knee = INF
	_skin = INF
	var first: float = m[2]
	var gap: float = m[3]
	var shot := 0
	var each := Callable()
	var each_from := 0.0
	var todo: Array = (m[4] as Array).duplicate()
	var ticks := roundi((first + gap * (COLS - 1)) / T) + 2
	for i in ticks:
		_now = i * T
		while not todo.is_empty() and _now >= float(todo[0][0]) - 1e-6:
			var what: Variant = todo.pop_front()[1]
			if what is Callable:
				var r: Variant = (what as Callable).call(0.0)
				if r is Dictionary:
					each = what
					each_from = _now
			else:
				each = Callable()
				kit._press("a", what)
		if each.is_valid():
			kit._press("a", each.call(_now - each_from))
		kit._step()
		_aim_camera(m[1])      # also without pictures: a body far from the camera is posed less often
		var take: bool = out != "" and shot < COLS and _now >= first + gap * shot - T * 0.5
		if take:
			label.text = "%s\n%.2f" % [m[0], _now]
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			_tile(shot)
			shot += 1
		await get_tree().process_frame
	if out != "":
		row += 1
		if row >= ROWS:
			_save_sheet()
	_report(m[0])
	sk.skeleton_updated.disconnect(_watch)
	body.free()

func _play_takes(path: String, only: Array) -> void:
	var from: Node = (load(path) as PackedScene).instantiate()
	var lib: AnimationLibrary = (from.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_library("")
	var model: Node3D = (load("res://assets/models/characters/veto.glb") as PackedScene).instantiate()
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	model.scale = Vector3.ONE * (Avatar.HEAD_HEIGHT / sk.get_bone_global_rest(sk.find_bone("Head")).origin.y)
	model.rotation.y = PI
	add_child(model)
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.add_animation_library(&"t", lib)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for id in lib.get_animation_list():
		if not (only.is_empty() or only.any(func(o: String) -> bool: return String(id).contains(o))):
			continue
		var length := lib.get_animation(id).length
		player.play(StringName("t/" + id))
		var low := INF
		for i in COLS:
			player.seek(length * i / (COLS - 1.0), true)
			await get_tree().process_frame
			for b: String in ["LeftToes", "RightToes"]:
				low = minf(low, (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin).y)
			if out != "":
				_look(FALL, Vector3.ZERO)
				label.text = "%s\n%.2f" % [id, length * i / (COLS - 1.0)]
				view.render_target_update_mode = SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				_tile(i)
		print("TAKE %-24s %.2f s, hips start %s end %s, lowest toe %.3f" % [id, length, _hips(lib.get_animation(id), 0.0), _hips(lib.get_animation(id), length), low])
		row += 1
		if row >= ROWS:
			_save_sheet()
	model.free()
	from.free()

static func _hips(a: Animation, t: float) -> String:
	var track := a.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
	return "none" if track < 0 else str(a.position_track_interpolate(track, t).snappedf(0.01))

func _aim_camera(v: Array) -> void:
	var at: Vector3 = mm.combatants["a"]["pos"]
	if body.avatar.is_dead():
		at = body.avatar._ragdoll.point(AvatarRagdoll.P.PELVIS) * Vector3(1, 0, 1)
	at.y *= float(v[4]) if v.size() > 4 else 0.0
	_look(v, at)

func _look(v: Array, at: Vector3) -> void:
	var dir := Vector3(0, 0, -1).rotated(Vector3.UP, -deg_to_rad(v[0]))
	cam.fov = v[3]
	cam.position = at + dir * float(v[1]) + Vector3(0, float(v[2]) + 0.15, 0)
	cam.look_at_from_position(cam.position, at + Vector3(0, v[2], 0))
	var near: Camera3D = get_node("Near")
	near.global_transform = cam.transform.translated(dir * far)
	near.fov = 75.0

func _tile(col: int) -> void:
	if sheet == null:
		sheet = Image.create(TILE.x * COLS, TILE.y * ROWS, false, Image.FORMAT_RGB8)
	var img := view.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
	sheet.blit_rect(img, Rect2i(Vector2i.ZERO, TILE), Vector2i(col * TILE.x, row * TILE.y))

func _save_sheet() -> void:
	if sheet == null or row == 0:
		return
	sheet.crop(TILE.x * COLS, TILE.y * row)
	sheet.save_jpg("%s/strip_%02d.jpg" % [out, sheet_no], 0.9)
	sheet = null
	row = 0
	sheet_no += 1

# ------------------------------------------------------------------ numbers

func _watch() -> void:
	if not is_instance_valid(body) or body.avatar == null:
		return
	var av: Avatar = body.avatar
	var sk: Skeleton3D = av._skeleton
	for k: int in [AvatarPose.LL_L, AvatarPose.LL_R]:
		_knee = minf(_knee, (sk.global_transform * av._pose.gp[k]).y - av.global_position.y)
	if Engine.get_process_frames() % 3 == 0:
		_skin = minf(_skin, skin_low(av, _skin_of) - (av.global_position.y if not av.is_dead() else 0.0))
	var eye := av.eye_transform().origin - av.global_position
	_heads.append(Vector2(eye.y, eye.dot(Basis(Vector3.UP, av.state.aim_yaw) * Vector3.FORWARD)))
	if trace:
		var p := av._pose
		var line := "%.2f skin %+.2f hips %.2f axis %.1f steps %.2f stride %.2f warp %.0f hips %.0f" % [_now, skin_low(av, _skin_of) - (av.global_position.y if not av.is_dead() else 0.0), p.rp[0].y, av._axis, av._tree.get(&"parameters/gait/scale"), p.stride, rad_to_deg(p.warp), rad_to_deg(av._legs_yaw)]
		for s in 2:
			var ul := AvatarPose.UL_L + s * 3
			var kn := p.rp[ul + 1] - p.rp[ul]
			var an := p.rp[ul + 2] - p.rp[ul]
			line += " | knee (%.2f %.2f %.2f) ankle (%.2f %.2f %.2f)" % [kn.x, kn.y, kn.z, an.x, an.y, an.z]
			line += " %s clip %.3f high, off %.2f, gap %.2f reach %.2f toes %.0f roll %.0f" % [["free ", "PLANT", "step "][p._mode[s]], p._clip_at[s].y, Vector2(p._clip_at[s].x - av.global_position.x, p._clip_at[s].z - av.global_position.z).length(), Vector2(p._gap[s].x, p._gap[s].z).length(), p._reach[s], rad_to_deg(asin(p.gb[ul + 2].y.normalized().y)), rad_to_deg(asin(p.gb[ul + 2].x.normalized().y))]
		var flat := p.arms._flat.transposed()
		for s in 2:
			var ua := AvatarPose.UA_L if s == 0 else AvatarPose.UA_R
			var to := flat * (p.rp[ua + 2] - p.rp[ua])
			var el := flat * (p.rp[ua + 1] - (p.rp[ua] + p.rp[ua + 2]) * 0.5)
			var m := p.arms._hands[s]
			line += " || %s %d left %.2f wrist (%.2f %.2f %.2f) elbow (%.2f %.2f %.2f) hand %.0f forearm %.0f" % ["LR"[s], m.by % 16, m.left, to.x, to.y, -to.z, el.x, el.y, -el.z, rad_to_deg(p.arms._roll[s]), rad_to_deg(p._roll[s])]
		print(line)
	for s in 2:
		var b: int = av._pose._b[&"LeftToes" if s == 0 else &"RightToes"]
		_toes[s].append(sk.global_transform * sk.get_bone_global_pose(b).origin)
	for j in JOINTS:
		var q := sk.get_bone_pose_rotation(av._pose._b[j])
		if _last.has(j):
			var step: Quaternion = (_last[j] as Quaternion).inverse() * q
			if _turn.has(j):
				var change: float = rad_to_deg((_turn[j] as Quaternion).angle_to(step))
				if change > _jolt[0]:
					_jolt = [change, String(j), _now]
			_turn[j] = step
		_last[j] = q

## Height of the lowest point of a body's skin, as it is drawn now (worked out on its coarsest version).
static func skin_low(av: Avatar, kept: Dictionary) -> float:
	var sk := av._skeleton
	if kept.get("mesh") != av._shade.mesh:
		var arrays := (av._shade.mesh as ArrayMesh).surface_get_arrays(0)
		kept.merge({"mesh": av._shade.mesh, "at": arrays[Mesh.ARRAY_VERTEX], "bones": arrays[Mesh.ARRAY_BONES], "weights": arrays[Mesh.ARRAY_WEIGHTS]}, true)
	var rows: Array[Vector4] = []
	for i in av._shade.skin.get_bind_count():
		var name_ := av._shade.skin.get_bind_name(i)
		var bone := sk.find_bone(name_) if name_ != &"" else av._shade.skin.get_bind_bone(i)
		var x := sk.global_transform * sk.get_bone_global_pose(bone) * av._shade.skin.get_bind_pose(i)
		rows.append(Vector4(x.basis.x.y, x.basis.y.y, x.basis.z.y, x.origin.y))
	var at: PackedVector3Array = kept["at"]
	var bones: PackedInt32Array = kept["bones"]
	var weights: PackedFloat32Array = kept["weights"]
	var per := bones.size() / at.size()
	var low := INF
	for v in at.size():
		var p := Vector4(at[v].x, at[v].y, at[v].z, 1.0)
		var y := 0.0
		for j in per:
			var w := weights[v * per + j]
			if w > 0.0:
				y += rows[bones[v * per + j]].dot(p) * w
		low = minf(low, y)
	return low

func _report(name_: String) -> void:
	var low := INF
	for s in 2:
		for p: Vector3 in _toes[s]:
			low = minf(low, p.y)
	var slid := 0.0
	var sec := 0.0
	var worst := 0.0
	for s in 2:
		var run := 0.0
		for i in range(1, _toes[s].size()):
			var a: Vector3 = _toes[s][i - 1]
			var b: Vector3 = _toes[s][i]
			if a.y < low + 0.03 and b.y < low + 0.03:
				var d := Vector2(b.x - a.x, b.z - a.z).length()
				slid += d
				run += d
				sec += T
				worst = maxf(worst, run)
			else:
				run = 0.0
	var late := _heads.slice(_heads.size() / 2)
	late.sort()
	print("STRIP %-18s feet down %.2f s, sliding %.2f m/s, worst step %3.0f cm, lowest toe %+.3f m, hardest jolt %4.1f deg a frame (%s at %.2f s), eyes %.2f m (%.2f..%.2f) %+.2f ahead, knee %.2f, skin %+.2f" % [
		name_, sec, slid / maxf(sec, T), worst * 100.0, low, _jolt[0], _jolt[1], _jolt[2], late[late.size() / 2].x, late[0].x, late[-1].x, late[late.size() / 2].y, _knee, _skin])
