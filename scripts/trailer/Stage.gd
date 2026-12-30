extends Node
## The film set for the trailer: runs the real game off screen, moves players from a script through the match's own
## rules, and drives a camera with a lens, focus and a hand on it. The shots themselves are in Shots.gd.
##   tools/trailer/render.sh <shot,shot,...> [strip|draft|final]
## Nothing in the game uses this folder.

const LENS := 66.0 # degrees from top to bottom through a player's eyes: tighter than the game's 90, so people are not dots
const PRE := 1.2 # seconds played before a take starts: light settles, bodies find their feet

var main: Node
var player: PlayerController
var hud: Hud
var fps := 60.0
var draft := true

## Seconds of game time since the take began (slowed when the film is), and seconds of film. Both start below zero.
var T := 0.0
var M := 0.0

var mount: Node3D
var cam: Camera3D
var lens: CameraAttributesPractical
var _each := Callable()
var _look: Array = []
var _path := Callable()     # (film second) -> a camera key, instead of _look
var _lock := {}             # {id, offset, amount}: the camera turns with a player
var _lock_at := Vector3.INF
var _shake := 0.35
var _noise := FastNoiseLite.new()
var _outside := false
var _acts: Dictionary = {}  # combatant id -> Callable(t, body, input, combatant)
var _scale := 1.0
var _tick0 := 0             # the match's step when the take began, and the second it stood for
var _t0 := 0.0
var _span := 1              # steps between two questions to the player being asked: 1, or 2 for a bot
var _peek := false          # asked only where they look, for the picture between two steps: no key counts
var _eye := Vector3.ZERO
var _props: Array[Node] = [] # made for one shot, gone after it
var _pruned: Array = [] # leaves taken off for one shot: [multimesh, index, where it was]
var hands := 68.0           # the lens on the weapon in the hands: a weapon change would put the game's back
var reach := 1.0            # what a rifle's scope shows, narrowed: 0.6 brings the target nearer than the game does

## A player whose keys come from a shot's script.
class Puppet extends BotBrain:
	var film: Node
	var act: Callable
	func _init() -> void:
		super("site_a", 0)
	func compute(_mm: Node, c: Dictionary, b: MoveBody, _dt: float, _frozen: bool) -> MoveInput:
		var i := MoveInput.new()
		i.yaw = c["yaw"]
		i.pitch = c["pitch"]
		if act.is_valid():
			film._span = 2
			film._eye = Vector3(b.px, b.py + MoveSim.eye_height(b), b.pz)
			act.call(film.clock(), b, i, c)
		return i

static func arg(key: String, fallback: String = "") -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback

func _ready() -> void:
	process_priority = 1000 # after everybody has moved
	seed(7)
	draft = arg("--take", "draft") == "draft"
	fps = float(arg("--fps", "60"))
	GameConfig.player_name = "Veto"
	GameConfig.base_fov = _tall(LENS)
	GameConfig.master_volume = 1.0
	GameConfig.sfx_volume = 1.0
	GameConfig.voice_volume = 0.0
	GameConfig.music_volume = 0.0
	GameConfig.graphics_quality = arg("--quality", "ultra")
	GameConfig.render_scale = 1.0
	GameConfig.upscaler = "off" # its smear between frames is not for slow motion
	GameConfig.show_fps = "off"
	GameConfig.reduce_motion = false
	Engine.max_fps = 0
	GameConfig.finishes = {}
	GameConfig.reticles = {"merlin": "mildot", "kestrel": "mildot", "harrier": "mildot", "peregrine": "mildot"}
	main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	GameConfig.apply_audio_volumes()
	player = main.get("player")
	hud = main.get("ui").get("hud_root")
	for id: String in WeaponDB.MASTERY:
		MatchManager.profile["mastery"][id] = 9999.0 # every finish may be worn; nothing of this run is saved (--autoplay)
	_noise.seed = 11
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3
	mount = Node3D.new()
	add_child(mount)
	cam = Camera3D.new()
	cam.near = 0.03
	cam.far = 420.0
	cam.cull_mask = 1
	mount.add_child(cam)
	RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, true)
	RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
	Engine.physics_ticks_per_second = int(fps * 4.0) # the match places people between two of its steps by these
	RenderingServer.frame_post_draw.connect(_grab)
	_listen()
	await frames(20)
	for shot: String in arg("--shots").split(",", false):
		print("SHOT ", shot)
		await call(shot)
		_wipe()
	print("TRAILER_DONE")
	get_tree().quit()
	await frames(4)
	OS.kill(OS.get_process_id())

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

## Between two of its steps the match places people by the clock on the wall. A film has only its own.
func _physics_process(_delta: float) -> void:
	MatchManager._phys_usec = 0

func _process(delta: float) -> void:
	Avatar.movie_dt = delta
	T += delta
	M += 1.0 / fps
	if _each.is_valid():
		_each.call(M)
	# The match asks its players sixty times a second, its bots thirty. The film has more frames than that, so between
	# two questions everybody's look goes on turning.
	_peek = true
	for id: String in _acts:
		var c: Dictionary = MatchManager.combatants.get(id, {})
		if c.is_empty() or not c["alive"]:
			continue
		var b: MoveBody = MatchManager.get_body(id)
		var i := MoveInput.new()
		i.yaw = c["yaw"]
		i.pitch = c["pitch"]
		_eye = MatchManager.get_view_pos(id) + Vector3(0, MoveSim.eye_height(b), 0)
		(_acts[id] as Callable).call(T, b, i, c)
		c["yaw"] = i.yaw
		c["pitch"] = i.pitch
		if id == MatchManager.local_id:
			player.yaw = i.yaw
			player.pitch = i.pitch
	_peek = false
	player.vm_camera.fov = _tall(hands)
	if not _outside and reach != 1.0:
		player.camera.fov *= lerpf(1.0, reach, smoothstep(0.3, 1.0, player.ads_progress))
	if _outside:
		player.vm_canvas.visible = false
		_aim_camera()
		cam.current = true
	if fps > 60.0 and not get_viewport().use_taa: # that one moves the picture itself
		_nudge(mount if _outside else player.camera, cam.fov if _outside else player.camera.fov)
		if not _outside:
			_nudge(player.vm_camera, _tall(hands))
	if arg("--take") == "strip":
		OS.delay_msec(6) # leaves the graphics card room for whoever is using the computer

## The angles are those of a picture that lies down. One that stands up takes in more of the height, to keep some of the width.
func _tall(fov: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * 1.4)) if upright() else fov

func upright() -> bool:
	return get_window().size.y > get_window().size.x

## The pictures blended into one are taken a fraction of a pixel apart, in rounds of four that add up to nothing: the soft
## lens is worked out after the edges are smoothed and leaves them in steps, this way they come out clean.
const NUDGE: Array[Vector2] = [Vector2(-0.125, -0.375), Vector2(0.375, -0.125), Vector2(0.125, 0.375), Vector2(-0.375, 0.125)]
func _nudge(n: Node3D, fov: float) -> void:
	var by := NUDGE[Engine.get_process_frames() % 4] * deg_to_rad(fov) / get_window().size.y
	n.rotate_object_local(Vector3.RIGHT, by.x)
	n.rotate_object_local(Vector3.UP, by.y)

## Seconds since the take began as the match counts them: exact to its step, the same at any frame rate.
func clock() -> float:
	return _t0 + float(MatchManager.tick - _tick0) * MoveSim.TICK

## True on one step only, at second `at`: for keys that are pressed, not held.
func once(at: float) -> bool:
	if _peek:
		return false
	var k := MatchManager.tick - _tick0 - roundi((at - _t0) / MoveSim.TICK)
	return k >= 0 and k < _span

## True once per key of `st`, on the step it is first asked: for keys pressed when a place is reached, not at a second.
func first(st: Dictionary, key: String) -> bool:
	if _peek or st.has(key):
		return false
	st[key] = clock()
	return true

## Seconds since first() said yes to that key, -1 before. Between two steps the film's own clock runs on: a turn is smooth.
func since(st: Dictionary, key: String) -> float:
	return (T if _peek else clock()) - float(st[key]) if st.has(key) else -1.0

func _listen() -> void:
	var who := func(id: String) -> String: return str(MatchManager.combatants.get(id, {}).get("name", id))
	MatchManager.kill_logged.connect(func(e: Dictionary) -> void:
		MatchManager.combatants[e["victim_id"]]["respawn_timer"] = 999.0 # nobody gets up again in a film
		_say("kill %s > %s %s %.0fm" % [e["killer"], e["victim"], " ".join(e["tags"]), e["distance"]]))
	MatchManager.medal_earned.connect(func(m: String, id: String) -> void: _say("medal %s %s" % [m, who.call(id)]))
	MatchManager.shot_fired.connect(func(id: String, w: String, _a: Vector3, _b: Vector3, _i: Dictionary) -> void: _say("shot %s %s" % [who.call(id), w]))
	MatchManager.player_hit.connect(func(id: String, _a: String, n: int, z: String, _d: Vector3, _k: bool, _w: String) -> void: _say("hit %s %s %d" % [who.call(id), z, n]))
	MatchManager.player_jumped.connect(func(id: String) -> void: _say("jump %s" % who.call(id)))
	MatchManager.player_landed.connect(func(id: String, v: float) -> void: _say("land %s %.1f %v" % [who.call(id), v, MatchManager.combatants[id]["pos"]]))
	MatchManager.explosion.connect(func(k: String, p: Vector3, _r: float) -> void: _say("explosion %s %v" % [k, p]))
	MatchManager.throw_started.connect(func(id: String, k: String) -> void: _say("throw %s %s" % [who.call(id), k]))
	MatchManager.streak_used.connect(func(id: String, k: String) -> void: _say("streak %s %s" % [who.call(id), k]))
	MatchManager.bomb_state_changed.connect(func(k: String, p: Vector3, _s: String, _t: float) -> void: _say("bomb %s %v" % [k, p]))

func _say(what: String) -> void:
	if _rolling:
		print("SAY %6.2f %s" % [M, what])

# ------------------------------------------------------------------------------------------------ takes

## Rolls: plays `pre` seconds of film unseen, then `secs`. `each(m)` runs on every drawn frame with the film's clock,
## also before the start (m below zero), so a move is already going when the picture opens. `scale` is the speed of the
## action (0.1 is ten times slower); slow() changes it on the way.
func take(shot: String, secs: float, each: Callable = Callable(), pre: float = PRE, scale: float = 1.0) -> void:
	get_viewport().use_taa = shot in SMOOTH
	for pair: String in arg("--need").split(",", false): # no longer than the cut shows (edit.py --need)
		if pair.get_slice("=", 0) == shot:
			secs = minf(secs, ceilf(float(pair.get_slice("=", 1)) * 60.0 - 0.01) / 60.0)
	slow(scale)
	_t0 = -pre * scale
	T = _t0
	M = -pre
	_tick0 = MatchManager.tick
	_each = each
	_left = roundi(secs * fps)
	_rolling = true
	if _outside:
		_lens_speed(12.0)
	var clips := arg("--clips")
	if clips != "":
		_pipe = _encoder(clips + "/" + shot, roundi(secs * fps))
	while M < -0.5 / fps:
		await get_tree().process_frame
	_lens_speed(0.6)
	# awake at the start of a frame: the one that has just been drawn is the first of the take
	var first := Engine.get_process_frames() - 1
	var n := roundi(secs * fps)
	await frames(n)
	if _pipe != null:
		_pipe.close()
		_pipe = null
	print("TAKE %s %d %d" % [shot, first, first + n - 1])
	_rolling = false
	_each = Callable()
	slow(1.0)
	# the frames are turned into a clip and deleted before the next shot starts: one heavy job at a time, little disk
	var go := arg("--go")
	if go != "":
		while not FileAccess.file_exists(go + "/" + shot):
			OS.delay_msec(100)

## The engine's soft shadows have a grain, the same in every picture, so it stays on the film like a net, on smoke most of
## all. In these takes it changes from picture to picture and blends away. Not in the others: this swallows sparks and tracers.
const SMOOTH := ["front", "hall", "square", "pigeons", "boots", "shaft", "side_a", "side_d", "edge", "wall_out", "smoke"]

var _pipe: FileAccess
var _left := 0
var _rolling := false

## The shutter of a final render: how many of the pictures drawn for one frame of film it is open for. Half of them, as on a
## film camera: a blade that spins stays a blade.
func _open(sub: int) -> int:
	return sub if sub < 8 else sub / 2

## Final renders: every frame of a take goes straight to the encoder, which blends them into frames of film (in linear
## light, so a tracer or a lamp keeps its brightness when it smears). No frames on disk.
func _encoder(file: String, n: int) -> FileAccess:
	var size := get_window().size
	if arg("--take") == "strip": # twelve frames on one sheet, the film second in each corner, and a small clip for a first edit
		var step := maxi(1, ceili(n / 12.0))
		return OS.execute_with_pipe("ffmpeg", ["-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "%dx%d" % [size.x, size.y], "-r", str(int(fps)), "-i", "-",
			"-filter_complex", "[0:v]split[a][b];[a]select='not(mod(n,%d))',scale=640:-2,drawtext=font=monospace:fontsize=20:fontcolor=white:box=1:boxcolor=black@0.6:x=6:y=6:text='%%{pts}',tile=3x4[s]" % step,
			"-map", "[b]", "-c:v", "libx264", "-preset", "veryfast", "-crf", "18", "-pix_fmt", "yuv420p", file + ".mp4",
			"-map", "[s]", "-frames:v", "1", "-q:v", "3", file + ".jpg"], true)["stdio"]
	var sub := _open(roundi(fps / 60.0))
	var blend := "" if sub < 2 else ("format=gbrp16le,lutrgb=r='pow(val/65535,2.2)*65535':g='pow(val/65535,2.2)*65535':b='pow(val/65535,2.2)*65535'," \
		+ "tmix=frames=%d,select='eq(mod(n,%d),%d)'," % [sub, sub, sub - 1] \
		+ "lutrgb=r='pow(val/65535,1/2.2)*65535':g='pow(val/65535,1/2.2)*65535':b='pow(val/65535,1/2.2)*65535',")
	var d := OS.execute_with_pipe("ffmpeg", ["-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "%dx%d" % [size.x, size.y],
		"-r", str(int(fps)), "-i", "-", "-vf", blend + "setpts=N/60/TB", "-r", "60", "-c:v", "libx264", "-preset", "fast", "-crf", "8",
		"-pix_fmt", "yuv444p", file + ".mp4"], true)
	return d["stdio"]

func _grab() -> void:
	if _pipe == null or M < -0.5 / fps or _left <= 0:
		return
	_left -= 1
	var sub := roundi(fps / 60.0)
	if _left % sub >= _open(sub):
		return
	var img := get_viewport().get_texture().get_image()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	_pipe.store_buffer(img.get_data())

## Speed of the film from here on: 0.1 is ten times slower.
func slow(scale: float) -> void:
	_scale = scale
	Engine.time_scale = scale

# ------------------------------------------------------------------------------------------------ camera

## Outside camera. Keys are [film second, position, point looked at, lens angle, roll in degrees], smooth between them.
func shoot(keys: Array, hand: float = 0.35) -> void:
	_outside = true
	_look = keys
	_path = Callable()
	_lock = {}
	_lock_at = Vector3.INF
	_shake = hand
	if cam.attributes == null or lens == null:
		lens = CameraAttributesPractical.new()
		var a: CameraAttributesPractical = Atmosphere.current.world_env.camera_attributes
		if a != null:
			lens = a.duplicate()
		cam.attributes = lens
	focus(0.0)
	hud.visible = false
	player.vm_canvas.visible = false

## The camera works itself out: `path(m)` gives a key.
func ride(path: Callable, hand: float = 0.35) -> void:
	shoot([], hand)
	_path = path

## The camera turns with a player, `amount` of the way from where the keys point (1 all the way), a little behind them.
func follow(id: String, offset := Vector3(0, 1.1, 0), amount: float = 1.0, quick: float = 9.0) -> void:
	_lock = {"id": id, "offset": offset, "amount": amount, "quick": quick}

func _lens_speed(v: float) -> void:
	if lens != null:
		lens.auto_exposure_speed = v

## Sharp at `dist` metres, soft before and behind. 0 turns it off.
func focus(dist: float, soft: float = 0.06, depth: float = 0.35) -> void:
	if lens == null:
		return
	lens.dof_blur_near_enabled = dist > 0.0
	lens.dof_blur_far_enabled = dist > 0.0
	lens.dof_blur_amount = soft
	lens.dof_blur_far_distance = dist * (1.0 + depth * 0.5)
	lens.dof_blur_far_transition = dist * depth * 4.0
	lens.dof_blur_near_distance = dist * (1.0 - depth * 0.5)
	lens.dof_blur_near_transition = dist * depth

func focus_on(p: Vector3, soft: float = 0.06, depth: float = 0.35) -> void:
	focus(maxf(0.1, mount.global_position.distance_to(p)), soft, depth)

func _at(m: float) -> Array:
	var n := _look.size()
	var i := 0
	while i < n - 2 and m > float(_look[i + 1][0]):
		i += 1
	var a: Array = _look[i]
	if i == n - 1:
		return [m, a[1], a[2], a[3], _roll(a)]
	var b: Array = _look[i + 1]
	var span := float(b[0]) - float(a[0])
	var u := (m - float(a[0])) / span
	if n == 2:
		# one straight move at an even speed, going on past both ends
		return [m, (a[1] as Vector3).lerp(b[1], u), (a[2] as Vector3).lerp(b[2], u), lerpf(a[3], b[3], u), lerpf(_roll(a), _roll(b), u)]
	u = clampf(u, 0.0, 1.0)
	var p: Array = _look[maxi(i - 1, 0)]
	var q: Array = _look[mini(i + 2, n - 1)]
	var tp := float(p[0]) - float(a[0])
	var tq := float(q[0]) - float(a[0])
	var out: Array = [m]
	for k in [1, 2]:
		out.append((a[k] as Vector3).cubic_interpolate_in_time(b[k], p[k], q[k], u, span, tp, tq))
	out.append(cubic_interpolate_in_time(a[3], b[3], p[3], q[3], u, span, tp, tq))
	out.append(cubic_interpolate_in_time(_roll(a), _roll(b), _roll(p), _roll(q), u, span, tp, tq))
	return out

func _roll(k: Array) -> float:
	return float(k[4]) if k.size() > 4 else 0.0

func _aim_camera() -> void:
	if _look.is_empty() and not _path.is_valid():
		return
	var k: Array = _path.call(M) if _path.is_valid() else _at(M)
	var pos: Vector3 = k[1]
	var at: Vector3 = k[2]
	if not _lock.is_empty() and MatchManager.combatants.has(_lock["id"]):
		var there: Vector3 = MatchManager.get_view_pos(_lock["id"]) + _lock["offset"]
		_lock_at = there if _lock_at == Vector3.INF else _lock_at.lerp(there, 1.0 - exp(-float(_lock["quick"]) / fps))
		at = at.lerp(_lock_at, float(_lock["amount"]))
	# a hand holds it: slow drift and a small quick tremor, less through a long lens
	var s := _shake * clampf(float(k[3]) / 50.0, 0.25, 1.3)
	var w := func(row: float, speed: float) -> float: return _noise.get_noise_2d(M * speed + 40.0, row)
	pos += Vector3(w.call(1.0, 0.5), w.call(2.0, 0.6), w.call(3.0, 0.5)) * 0.07 * _shake
	mount.global_position = pos
	if pos.distance_squared_to(at) > 1e-6:
		mount.look_at(at, Vector3.UP if absf((at - pos).normalized().y) < 0.995 else Vector3.FORWARD)
	mount.rotate_object_local(Vector3.RIGHT, deg_to_rad(1.7 * s * w.call(5.0, 0.7) + 0.35 * s * w.call(6.0, 4.0)))
	mount.rotate_object_local(Vector3.UP, deg_to_rad(1.9 * s * w.call(7.0, 0.6) + 0.35 * s * w.call(8.0, 4.4)))
	mount.rotate_object_local(Vector3.BACK, deg_to_rad(_roll(k) + 1.2 * s * w.call(9.0, 0.5)))
	cam.fov = _tall(float(k[3]))

# ------------------------------------------------------------------------------------------------ the match

## An empty town with the match rules running: free play, no bots, the local player parked out of sight.
func town(map: String = "ribeira", park := Vector3(0, 3.2, -56)) -> void:
	MatchManager.config["freeplay_bots"] = "none"
	main.call("_on_deploy", "freeplay", map)
	MatchManager.config["freeplay_bots"] = "fighting" # their own brain moves them, and here that is a script
	MatchManager.combatants[MatchManager.local_id]["name"] = "Veto"
	MatchManager.combatants[MatchManager.local_id]["has_bomb"] = false
	MatchManager.bomb["status"] = "none"
	MatchManager.bomb["carrier_id"] = ""
	MatchManager._medal["blood"] = true # the first kill of every take would earn a medal for it
	MatchManager.place(MatchManager.local_id, park)
	player.input_override = func() -> MoveInput:
		var i := MoveInput.new()
		i.yaw = player.yaw
		i.pitch = player.pitch
		return i
	_outside = false
	_t0 = -1000.0 # until the take: a script placed early must not read the last take's clock
	_tick0 = MatchManager.tick
	light()
	paintings(false)
	var life := main.find_child("Life", true, false)
	if life != null:
		life.set("driven", true) # the birds mind the players, not the camera
		life.call("settle_all")
	await frames(30)

## The film's light: the game's own with less dust between the lens and the scene, deeper and cooler shade, more bloom.
## Each number multiplies what the map asks for; --light air=0.4,shade=0.8 tries others.
const LIGHT := {"air": 0.25, "haze": 0.35, "shade": 0.72, "sun": 1.25, "gold": 0.45, "exposure": 1.0, "glow": 1.4, "contrast": 1.11, "color": 1.12, "cool": 1.0, "fill": 1.0}
func light(change := {}) -> void:
	var v := LIGHT.duplicate()
	v.merge(change, true)
	for pair: String in arg("--light").split(",", false):
		v[pair.get_slice("=", 0)] = float(pair.get_slice("=", 1))
	var a := Atmosphere.current
	a.env.volumetric_fog_density = float(a.look["vol_density"]) * v["air"]
	a.env.fog_density = float(a.look["fog_density"]) * v["haze"]
	a.env.ambient_light_energy = float(a.look["ambient"]) * v["shade"]
	a.env.ambient_light_color = (a.look.get("fill", Color.WHITE) as Color).lerp(Color(0.70, 0.84, 1.0), v["fill"])
	a.env.sdfgi_energy = 1.6 * v["shade"]
	a.sun.light_energy = float(a.look["sun_energy"]) * v["sun"]
	a.sun.light_color = Color(1.0, 0.95, 0.88).lerp(a.look["sun_color"], v["gold"])
	a.env.tonemap_exposure = float(a.look["exposure"]) * v["exposure"]
	a.env.glow_intensity = float(a.look["glow"]) * v["glow"]
	var post := a._post_rect.material as ShaderMaterial
	var g: Dictionary = a.look["grade"]
	post.set_shader_parameter("contrast", float(g["contrast"]) * v["contrast"])
	post.set_shader_parameter("saturation", float(g["saturation"]) * v["color"])
	post.set_shader_parameter("shadow_tint", (g["shadow_tint"] as Color).lerp(Color(0.36, 0.50, 0.60), v["cool"]))
	post.set_shader_parameter("highlight_tint", Color(1.0, 0.98, 0.95).lerp(g["highlight_tint"], v["gold"]))
	post.set_shader_parameter("grain", 0.0) # the edit lays its own over everything, titles too

## The picture of real people stays out of every shot but its own.
func paintings(shown: bool) -> void:
	for n: Node in main.find_children("easter*", "", true, false):
		if n is Node3D:
			(n as Node3D).visible = shown

## Puts a player in the town. `act(t, body, input, combatant)` presses their keys, thirty times a second.
func actor(team: String, pos: Vector3, yaw_deg: float, weapon: String, act: Callable = Callable(), skin: String = "", alias: String = "") -> String:
	var n := MatchManager.team_ids(team).size()
	var c: Dictionary = MatchManager._add_bot(team, n)
	var id: String = c["id"]
	MatchManager._prepare_for_round(c, n)
	c["skin"] = skin if skin != "" else ("veto" if team == "attack" else "radar")
	if alias != "":
		c["name"] = alias
	var p := Puppet.new()
	p.film = self
	p.act = act
	MatchManager._priv[id]["brain"] = p
	if act.is_valid():
		_acts[id] = act
	MatchManager.give_weapon(id, weapon)
	MatchManager.place(id, pos)
	c["yaw"] = deg_to_rad(yaw_deg)
	c["mollies"] = 1
	c["flashes"] = 1
	c["smokes"] = 1
	MatchManager.state_changed.emit()
	return id

## The film's own birds, and the game's out of sight. They move with the clock of the action, slow motion and all.
func birds() -> MultiMeshInstance3D:
	for f: Dictionary in main.find_child("Life", true, false).get("_flocks"):
		(f["node"] as Node3D).visible = false
	var b: MultiMeshInstance3D = load("res://scripts/trailer/Birds.gd").new()
	return prop(b) as MultiMeshInstance3D

## Something made for this shot only.
func prop(n: Node) -> Node:
	add_child(n)
	_props.append(n)
	return n

## Takes the leaves off the trees within `r` of a point until the take is over: they stood in front of the man.
func prune(p: Vector3, r: float) -> void:
	for m: MultiMeshInstance3D in main.find_children("crown*", "MultiMeshInstance3D", true, false):
		for k in m.multimesh.instance_count:
			var leaf := m.multimesh.get_instance_transform(k)
			var stands := m.global_transform * leaf.origin
			if Vector2(stands.x - p.x, stands.z - p.z).length() < r:
				m.multimesh.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), leaf.origin))
				_pruned.append([m.multimesh, k, leaf])

func body(id: String) -> Avatar:
	var n: Node = MatchManager.combatants[id]["node"]
	return n.get("avatar") if n != null else null

## The local player, seen through their own eyes. `act(t, body, input, combatant)` presses the keys every tick.
func eyes(pos: Vector3, yaw_deg: float, weapon: String, act: Callable, show: Array = []) -> void:
	var id := MatchManager.local_id
	_outside = false
	cam.current = false
	MatchManager.give_weapon(id, weapon)
	MatchManager.place(id, pos)
	player.yaw = deg_to_rad(yaw_deg)
	player.pitch = 0.0
	_acts[id] = act
	player.input_override = func() -> MoveInput:
		var i := MoveInput.new()
		var b := MatchManager.get_body(id)
		i.yaw = player.yaw
		i.pitch = player.pitch
		_span = 1
		_eye = Vector3(b.px, b.py + MoveSim.eye_height(b), b.pz)
		act.call(clock(), b, i, MatchManager.combatants[id])
		return i
	player.camera.current = true
	player.set_viewmodel_active(true)
	hud.visible = true
	display(show)
	player.refresh_weapon_view()

## Draws the sights, the glass and the medals, and of the rest of the interface only the parts named here (names as in
## Hud.gd). Everything else moves to a layer the window does not draw, so nothing the interface does brings it back.
func display(show: Array) -> void:
	get_tree().root.canvas_cull_mask = 1
	var names := {}
	for p: Dictionary in hud.get_property_list():
		var v: Variant = hud.get(p["name"]) if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE else null
		if v is Control:
			names[v] = p["name"]
	var parts: Array[Node] = hud.get_children()
	for group: String in ["_rig", "_upper"]:
		if hud.get(group) is Control:
			parts.append_array((hud.get(group) as Control).get_children())
	for c in parts:
		if c is CanvasItem:
			var n: String = names.get(c, "")
			(c as CanvasItem).visibility_layer = 1 if n in show or n in ["_scope", "_flash", "_hurt", "_low", "center", "_rig", "_upper"] else 2
	_mute(main.get("ui"))

func _mute(n: Node) -> void:
	for c in n.get_children():
		if c == hud:
			continue
		if c is CanvasItem and not c.is_ancestor_of(hud):
			(c as CanvasItem).visibility_layer = 2
		else:
			_mute(c)

## A closer lens on the weapon in the hands (68 is the game's), and where it points across the picture.
func close_up(fov: float, shift: Vector2 = Vector2.ZERO) -> void:
	hands = fov
	UIPrefs.crosshair = "off"
	player.vm_camera.h_offset = shift.x
	player.vm_camera.v_offset = shift.y
	player.camera.attributes = null
	if fov < 60.0:
		var soft: CameraAttributesPractical = Atmosphere.current.world_env.camera_attributes.duplicate()
		soft.dof_blur_far_enabled = true
		soft.dof_blur_far_distance = 0.4
		soft.dof_blur_far_transition = 3.0
		soft.dof_blur_amount = 0.12
		player.camera.attributes = soft

func fx() -> FXManager:
	return main.get("fx_manager")

func _wipe() -> void:
	_each = Callable()
	slow(1.0)
	close_up(68.0)
	_acts.clear()
	GameConfig.finishes = {}
	GameConfig.shrike_finish = "carbon"
	if player.viewmodel._knife is ButterflyMoves:
		_knife_is("karambit", KnifeMoves.new())
	for p in _props:
		p.queue_free()
	_props.clear()
	for l: Array in _pruned:
		l[0].set_instance_transform(l[1], l[2])
	_pruned.clear()
	for id: String in MatchManager.combatants.keys():
		if id != MatchManager.local_id:
			MatchManager.remove_player(id)
	MatchManager.bullets.clear()
	fx().clear_all()
	GameConfig.base_fov = _tall(LENS)
	reach = 1.0
	UIPrefs.crosshair = "dot"
	var marks: Control = hud.center # the last take's points and medals
	marks._medals.clear()
	marks._arcs.clear()
	marks._hit_pops.clear()
	marks._tier_t = 0.0
	marks._hit_t = 0.0
	marks._still = false

# ------------------------------------------------------------------------------------------------ acting

## Turns to look at a point.
func face(i: MoveInput, at: Vector3) -> void:
	var a := _dir_to(_eye, at)
	i.yaw = a.x
	i.pitch = a.y

## Runs toward a point on the ground, looking there. True when there.
func go(i: MoveInput, to: Vector3, run: bool = true) -> bool:
	var d := Vector2(to.x - _eye.x, to.z - _eye.z)
	if d.length() < 0.4:
		return true
	i.yaw = atan2(-d.x, -d.y)
	i.pitch = 0.0
	i.forward = 1.0
	i.sprint = run
	return false

## A look that goes from point to point like a hand on a mouse: keys are [second, point or Callable -> point].
func gaze(i: MoveInput, keys: Array, t: float) -> void:
	var eye := _eye
	var k := 0
	while k < keys.size() - 1 and t > float(keys[k + 1][0]):
		k += 1
	var a := _dir_to(eye, keys[k][1])
	if k < keys.size() - 1:
		var u := clampf((t - float(keys[k][0])) / (float(keys[k + 1][0]) - float(keys[k][0])), 0.0, 1.0)
		var to := _dir_to(eye, keys[k + 1][1])
		# quick off the mark, a long soft landing
		u = 1.0 - pow(1.0 - u, 3.0) if keys[k].size() > 2 and keys[k][2] == "flick" else u * u * (3.0 - 2.0 * u)
		a = Vector2(lerp_angle(a.x, to.x, u), lerpf(a.y, to.y, u))
	i.yaw = a.x
	i.pitch = a.y

## Where a player's head or chest is, for face() and gaze().
func at(id: String, height: float = 1.5) -> Callable:
	return func() -> Vector3: return MatchManager.get_view_pos(id) + Vector3(0, height, 0)

## A throwable that is already where it goes off: smoke that stands before the picture opens.
func pop(type: String, where: Vector3, owner: String = "") -> void:
	MatchManager._seq += 1
	MatchManager.grenades.append({"id": MatchManager._seq, "type": type, "owner": owner, "team": "attack", "pos": where, "vel": Vector3.ZERO,
		"resting": true, "remaining": 0.01, "active": false, "radius": 0.0})

## A hit that is certain. `style` as the match writes it: {"wallbang": true, ...}
func strike(killer: String, victim: String, weapon: String, zone: String = "head", style: Dictionary = {}, dir := Vector3.ZERO) -> void:
	MatchManager._apply_damage(killer, victim, 200, weapon, style, MatchManager.combatants[killer]["pos"] + Vector3(0, 1.5, 0), zone, dir)

## The rifle a body holds as finely made as the one in the player's own hands, for a close lens.
func detail(id: String, finish: String = "carbon") -> Node3D:
	var g: AvatarKit.Gun = body(id)._arms.gun
	var gun: Node3D = (load(WeaponDB.get_model_path(g.id, finish)) as PackedScene).instantiate()
	for m: MeshInstance3D in g.near:
		m.layers = 0
	g.node.add_child(gun)
	g.near = gun.find_children("*", "MeshInstance3D", true, false)
	for p: String in g.parts: # the bolt and the rest of it go on moving
		var same := gun.find_child("part_" + p, true, false)
		if same != null:
			g.parts[p].append(same)
	return gun

## Folds the support hand of a body away: in front of the lens of its own rifle it is a pale lump that fills the picture.
class Tuck extends SkeletonModifier3D:
	func _process_modification() -> void:
		var s := get_skeleton()
		var b := s.find_bone("LeftHand")
		s.set_bone_pose_scale(b, Vector3.ONE * 0.02)

func tuck_hand(id: String) -> void:
	body(id)._skeleton.add_child(Tuck.new())

## The folding knife in the player's hands: its model and its moves in the place of the Karambit's.
func folding_knife() -> void:
	_knife_is("butterfly", ButterflyMoves.new())

func _knife_is(model: String, moves: KnifeMoves) -> void:
	var rig := player.viewmodel
	rig._knife = moves
	for fin: String in WeaponDB.FINISHES:
		var seat := WeaponDB.get_model_path("knife", fin)
		rig._model_cache[seat] = load(seat.replace("karambit", model))
		rig._pose_cache.erase(seat)

## The laser module on the weapon in the hands. Returns its beam: the game's own is a hair of light added to what lies
## behind it, lost against a wall in the sun, so for a close-up it gets one drawn with the weapon.
func laser_unit() -> Node3D:
	AttachVisuals.mount(player.viewmodel, ["laser"])
	var beam := Node3D.new()
	for l: AttachVisuals in player.viewmodel._model.find_children("*", "AttachVisuals", true, false):
		l.set_process(false)
		for r: Vector2 in [Vector2(0.0016, 1.0), Vector2(0.0050, 0.45), Vector2(0.0130, 0.16)]: # the core and what the dust makes of it
			var m := MeshInstance3D.new()
			var tube := CylinderMesh.new()
			tube.top_radius = r.x
			tube.bottom_radius = r.x
			tube.height = 30.0
			tube.radial_segments = 12
			m.mesh = tube
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(1.1, 0.07, 0.045) if r.y == 1.0 else Color(0.85, 0.0, 0.0, r.y)
			m.material_override = mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.layers = ViewmodelRig.LAYER
			m.basis = Basis(Vector3.RIGHT, PI * 0.5)
			m.position.z = -15.0
			beam.add_child(m)
		l._source.add_child(beam)
		beam.global_basis = player.viewmodel._model.global_basis.orthonormalized()
	return beam

## A point on the rifle of a body, in the world (weapon space: muzzle along -Z, the glass at eye height).
func on_gun(id: String, local: Vector3) -> Vector3:
	return body(id)._weapon.global_transform * local

static func _dir_to(eye: Vector3, p: Variant) -> Vector2:
	var at: Vector3 = (p as Callable).call() if p is Callable else p
	var d := at - eye
	return Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
