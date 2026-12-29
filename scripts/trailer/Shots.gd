extends "res://scripts/trailer/Stage.gd"
## The trailer's shots, in the order they are cut. Each is a function named by tools/trailer/render.sh.

## Checks the machinery: the first and the last frame of the take are white.
func proof() -> void:
	await town()
	shoot([[0.0, Vector3(8.5, 4.8, 2.5), Vector3(-3, 5.2, -16), 50.0], [1.0, Vector3(7.5, 4.8, 1.5), Vector3(-3, 5.2, -16), 50.0]])
	var white := ColorRect.new()
	white.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = 99
	add_child(layer)
	layer.add_child(white)
	await take("proof", 1.0, func(m: float) -> void:
		white.visible = absf(m) < 0.4 / fps or absf(m - 1.0 + 1.0 / fps) < 0.4 / fps)
	layer.queue_free()

## Many still frames from a list of cameras, to choose from: --looks <file.json> with
## [[name, [x,y,z], [x,y,z], lens, [team, x, y, z, yaw, weapon, skin]?], ...]; the last one puts somebody in the picture.
func looks() -> void:
	await town(arg("--map", "ribeira"), Vector3(0, 3.2, -56) if arg("--map", "ribeira") == "ribeira" else Vector3(0, 40, 0))
	if arg("--fog") != "":
		Atmosphere.roll_river_fog(0.35, 0.0)
		Atmosphere.roll_river_fog(float(arg("--fog")), 16.0)
	for l: Array in JSON.parse_string(FileAccess.get_file_as_string(arg("--looks"))):
		if l.size() > 4:
			var who: Array = l[4]
			actor(who[0], Vector3(who[1], who[2], who[3]), who[4], who[5], func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
				i.yaw = deg_to_rad(who[4]), who[6])
		shoot([[0.0, Vector3(l[1][0], l[1][1], l[1][2]), Vector3(l[2][0], l[2][1], l[2][2]), float(l[3])]], 0.0)
		await take("look_" + str(l[0]), 1.0 / fps, Callable(), 0.6)
		_wipe()

# ------------------------------------------------------------------------------------------------ cold open
# The sun stands over the river (+z), so a camera looking that way sees shapes and haze, one looking away sees colour.

## Over the dead roofs to the river, the sun in the mist. The first picture of the film.
func river() -> void:
	await town()
	light({"shade": 0.55, "exposure": 0.92, "gold": 0.9})
	var flock := birds()
	for k in 9: # they cross the sun from left to right, about a second in
		flock.flying(Vector3(3.8 * sin(k * 2.4), 30.3 + 1.2 * sin(k * 1.7 + 1.0), 0.2 + 4.0 * cos(k * 2.9)), Vector3(-5.5 - 0.5 * sin(k * 2.0), 0.1 + 0.3 * sin(k * 1.3), 2.0), k * 1.37, 1.6)
	shoot([[0.0, Vector3(-14, 20.5, -22), Vector3(-2.3, 26.2, 16.3), 58.0], [2.2, Vector3(-12.5, 20.1, -17.1), Vector3(-0.8, 25.7, 21.2), 58.0]], 0.15)
	await take("river", 2.2, func(_m: float) -> void: flock.pose(T))

## The town from over the water: the dead front on the quay, the white hill behind it.
func front() -> void:
	await town()
	Atmosphere.roll_river_fog(0.35, 0.0)
	Atmosphere.roll_river_fog(0.6, 16.0)
	shoot([[0.0, Vector3(41.5, 12.5, 82.0), Vector3(-9, 9.0, 10), 42.0], [2.0, Vector3(38.5, 16.5, 79.0), Vector3(-10, 8.5, 10), 43.0]], 0.25)
	await take("front", 2.2)
	Atmosphere.roll_river_fog(0.0, 0.0)

## The other way along the water. Not in the cut: the roofs open the film.
func quay() -> void:
	await town()
	Atmosphere.roll_river_fog(0.35, 0.0)
	Atmosphere.roll_river_fog(0.75, 16.0)
	shoot([[0.0, Vector3(-24.0, 0.55, 56.2), Vector3(14, 3.0, 55.5), 38.0], [3.6, Vector3(-20.5, 0.75, 55.8), Vector3(18, 3.4, 54.5), 36.0]], 0.4)
	await take("quay", 3.6)
	Atmosphere.roll_river_fog(0.0, 0.0)

func hall() -> void:
	await town()
	shoot([[0.0, Vector3(-28.9, 3.72, -34.0), Vector3(-31.6, 5.5, -12), 46.0], [2.6, Vector3(-30.9, 3.8, -33.2), Vector3(-31.8, 5.7, -12), 43.0]], 0.3)
	await take("hall", 2.8)

func square() -> void:
	await town()
	shoot([[0.0, Vector3(-0.6, 9.6, -14.6), Vector3(0.4, 3.4, 3), 44.0], [2.0, Vector3(0.2, 8.2, -13.6), Vector3(0.6, 3.9, 6), 42.0]], 0.3)
	await take("square", 2.0)

## A flock on a crate at the quay, black against the river. Then it goes, and the air is full of wings.
func pigeons() -> void:
	await town()
	var flock := birds()
	for k in 6:
		var x: float = [0.78, 1.24, 1.66, 2.12, 2.72, 2.45][k]
		flock.sitting(Vector3(x, 1.72, [44.95, 45.2, 44.9, 45.15, 45.0, 45.6][k]), [1.3, 2.7, 1.5, -1.6, 0.4, 2.0][k],
			1.55 + [0.12, 0.05, 0.0, 0.08, 0.16, 0.24][k], Vector3([-2.4, -1.2, 0.4, 1.3, 2.4, 0.9][k], 2.1 + 0.35 * sin(k * 1.9), -1.4 + 0.8 * cos(k * 2.2)))
	shoot([[0.0, Vector3(0.1, 1.62, 42.7), Vector3(1.42, 1.94, 45.0), 38.0], [2.8, Vector3(0.45, 1.66, 42.95), Vector3(1.5, 2.04, 45.0), 40.0]], 0.4)
	focus(2.6, 0.07, 0.7)
	await take("pigeons", 3.4, func(m: float) -> void:
		if m > 1.82:
			slow(0.16)
		flock.pose(T))

# ------------------------------------------------------------------------------------------------ build

## Out of the arch, into the light.
func boots() -> void:
	await town()
	actor("attack", Vector3(0.25, 3.2, -20.7), 180.0, "peregrine", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.yaw = PI
		i.forward = 1.0)
	shoot([[0.0, Vector3(1.15, 3.42, -12.7), Vector3(0.2, 3.62, -17.0), 30.0], [1.8, Vector3(1.0, 3.38, -12.3), Vector3(0.25, 3.62, -15.4), 32.0]], 0.4)
	focus(3.2, 0.09, 0.5)
	await take("boots", 1.8, Callable(), 1.2, 0.5)

## Out of the white of the portal, into the light bars of the market hall.
func shaft() -> void:
	await town()
	actor("defense", Vector3(-31.0, 3.2, -11.2), 0.0, "harrier", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(-33.0, 4.7, -20))
		i.pitch = 0.0
		i.forward = 1.0, "tundra")
	shoot([[0.0, Vector3(-34.4, 3.55, -23.6), Vector3(-31.6, 5.1, -13), 36.0], [2.0, Vector3(-34.2, 3.5, -23.0), Vector3(-31.8, 5.05, -13), 34.0]], 0.35)
	await take("shaft", 2.0, Callable(), 2.0, 0.5)

## Attackers along the river, side by side, the low sun on them.
func side_a() -> void:
	await town()
	for k in 3:
		actor("attack", Vector3([10.6, 12.4, 12.0][k], 0, [50.4, 49.5, 51.6][k]), 90.0, ["peregrine", "merlin", "kestrel"][k], func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
			i.yaw = PI * 0.5
			i.forward = 1.0, ["veto", "diesel", "nitro"][k])
	shoot([[0.0, Vector3(0.6, 0.55, 50.9), Vector3(8.0, 1.25, 49.9), 27.0], [1.6, Vector3(0.9, 0.5, 50.9), Vector3(8.0, 1.35, 49.9), 28.0]], 0.4)
	focus(7.6, 0.06, 0.7)
	await take("side_a", 1.6, Callable(), 1.0, 0.5)

## Defenders at the top of the stair street, looking down on us.
func side_d() -> void:
	await town()
	for k in 3:
		var x: float = [0.2, -1.5, 1.8][k]
		actor("defense", Vector3(x, 3.2, [0.9, -0.2, -0.5][k]), 180.0, ["harrier", "peregrine", "merlin"][k], func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
			i.yaw = PI
			i.pitch = -0.12
			i.forward = 1.0, ["radar", "tundra", "eclipse"][k])
	shoot([[0.0, Vector3(0.7, 2.75, 10.4), Vector3(0.1, 4.4, 4), 24.0], [1.6, Vector3(0.6, 2.7, 10.2), Vector3(0.1, 4.55, 4), 26.0]], 0.4)
	await take("side_d", 1.6, Callable(), 0.9, 0.5)

## The far end of the square through the glass of a rifle, and in the glass the man on the roof. Then the glass is all there is.
func glass() -> void:
	await town()
	var id := actor("defense", NEST, 90.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, PERCH + Vector3(0, 1.0 + 0.05 * sin(t * 1.7), 0.25 * sin(t * 1.1)))
		i.ads = true, "eclipse")
	var mark := actor("attack", PERCH, -90.0, "peregrine", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, NEST + Vector3(0, 1.5, 0)), "veto")
	await frames(3)
	tuck_hand(id)
	var gun := detail(id)
	# what the lens sees, for its reflection
	var room := SubViewport.new()
	room.size = Vector2i(768, 768)
	room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	room.world_3d = get_viewport().world_3d
	prop(room)
	var eye := Camera3D.new()
	eye.fov = 30.0
	eye.cull_mask = 1
	eye.near = 0.3
	room.add_child(eye)
	var pane := MeshInstance3D.new()
	pane.mesh = QuadMesh.new()
	pane.mesh.size = Vector2(0.0415, 0.0415)
	var coat := ShaderMaterial.new()
	coat.shader = Shader.new()
	coat.shader.code = COATING
	coat.set_shader_parameter("room", room.get_texture())
	pane.material_override = coat
	gun.add_child(pane)
	pane.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.13, -0.3105))
	# round rings over the corners of the model's own: no player ever comes this close
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.045, 0.045, 0.05)
	steel.metallic = 0.8
	steel.roughness = 0.36
	for r: Vector3 in [Vector3(0.0209, 0.0011, -0.3141), Vector3(0.0244, 0.0006, -0.3148), Vector3(0.0287, 0.0010, -0.3139)]: # radius, thickness, where
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = r.x - r.y
		torus.outer_radius = r.x + r.y
		torus.rings = 160
		torus.ring_segments = 16
		ring.mesh = torus
		ring.material_override = steel
		gun.add_child(ring)
		ring.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.13, r.z))
	ride(func(m: float) -> Array:
		var l := on_gun(id, Vector3(0, 0.13, -0.312))
		var out := (on_gun(id, Vector3(0, 0.13, -1.312)) - l).normalized()
		eye.global_position = l + out * 0.7
		eye.look_at(MatchManager.get_view_pos(mark) + Vector3(0, 0.9, 0))
		var u := smoothstep(-0.2, 1.6, m)
		var side := out.cross(Vector3.UP).normalized()
		var from := l + out * lerpf(0.34, 0.108, u) + side * lerpf(0.16, 0.0, u) + Vector3(0, lerpf(-0.03, 0.0, u), 0)
		focus(from.distance_to(l), 0.10, 0.5)
		return [m, from, l + side * lerpf(-0.03, 0.0, u) + Vector3(0, lerpf(-0.008, 0.0, u), 0), 24.0, lerpf(-4.0, 0.0, u)], 0.02)
	await take("glass", 1.9, Callable(), 1.2)

const NEST := Vector3(1.0, 3.2, -9.6)     # the defender's, by the fountain

const PERCH := Vector3(-13.3, 7.45, -5.6) # the attacker's, on the edge of the west roof

const COATING := "
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform sampler2D room : source_color, filter_linear_mipmap;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	// a domed glass: the middle shows the town mirrored, the rim bends in everything round it
	vec2 q = p * (0.55 + 0.45 * r * r * r);
	vec3 c = texture(room, vec2(0.5 - q.x * 0.5, 0.5 + q.y * 0.5)).rgb;
	float l = dot(c, vec3(0.3, 0.6, 0.1));
	c = mix(c, l * vec3(0.45, 0.80, 1.0), 0.45);
	float rim = smoothstep(0.72, 1.0, r);
	c += rim * vec3(0.10, 0.34, 0.42) + smoothstep(0.90, 0.955, r) * smoothstep(1.0, 0.955, r) * vec3(0.7, 0.42, 0.9) * 0.5;
	c += pow(max(0.0, 1.0 - length(p - vec2(-0.42, -0.46)) * 2.6), 2.0) * vec3(1.0, 0.86, 0.62) * 1.6;
	ALBEDO = c * 0.62 * (1.0 - 0.75 * smoothstep(0.955, 1.0, r));
}
"

const SUNNY := Vector3(9.0, 0, 51.5) # the quay, looking along it, the sun over the left shoulder

## Hands on a rifle: the bolt goes home.
func bolt() -> void:
	await town()
	eyes(SUNNY, 90.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.yaw = PI * 0.5 + 0.03 * sin(t)
		i.pitch = 0.04
		i.fire_pressed = once(-0.14)
		if once(0.05): # the smoke of that shot stood in the sky as rings
			player.viewmodel._fx._smoke.restart()
			player.viewmodel._fx._smoke.emitting = false)
	close_up(30.0, Vector2(0.06, -0.09))
	await take("bolt", 1.0)

func mag() -> void:
	await town()
	eyes(SUNNY, 90.0, "harrier", func(t: float, _b: MoveBody, i: MoveInput, c: Dictionary) -> void:
		i.yaw = PI * 0.5 + 0.03 * sin(t)
		i.pitch = 0.04
		if t < -2.0:
			c["ammo"] = 1
		i.reload = once(-1.9))
	close_up(36.0, Vector2(0.01, -0.15))
	await take("mag", 1.2, Callable(), 2.2)

## The first pistol of every round, in gold, twice round the finger.
func spin() -> void:
	await town()
	GameConfig.shrike_finish = "gilt"
	eyes(SUNNY, 90.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.yaw = PI * 0.5 + 0.03 * sin(t)
		i.pitch = 0.04
		if once(-2.6):
			i.select_slot = "secondary"
		if once(-1.7):
			player.viewmodel.trigger_inspect())
	close_up(31.0, Vector2(0.075, -0.055))
	await take("spin", 1.6, Callable(), 2.8)

## A folding knife in low sun: open, shut, open.
func butterfly() -> void:
	await town()
	folding_knife()
	GameConfig.finishes = {"knife": arg("--finish", "gilt")}
	eyes(SUNNY, 90.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.yaw = PI * 0.5 + 0.03 * sin(t)
		i.pitch = 0.04
		if once(-1.6):
			i.select_slot = "melee"
		if once(-0.35):
			player.viewmodel.trigger_inspect())
	close_up(31.0, Vector2(0.075, -0.05))
	await take("butterfly", 3.2, Callable(), 1.8)

## A click, and the red line is there.
func laser() -> void:
	await town()
	var st := {}
	GameConfig.finishes = {"kestrel": "ember"}
	eyes(Vector3(-33.6, 3.2, -14.4), 0.0, "kestrel", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		gaze(i, [[-1.0, Vector3(-37, 4.7, -26)], [0.1, Vector3(-36.4, 4.7, -26)], [0.9, Vector3(-34.6, 4.75, -26)], [3.0, Vector3(-34.2, 4.75, -26)]], t))
	close_up(30.0, Vector2(0.045, -0.035))
	await take("laser", 1.6, func(m: float) -> void:
		if m > -0.9 and first(st, "fit"):
			st["beam"] = laser_unit()
		if st.has("beam"):
			(st["beam"] as Node3D).visible = m > 0.2 and not (m > 0.25 and m < 0.283), 1.4)

## Through that glass: the mil-dots find the man on the roof.
func scope_up() -> void:
	await town()
	var c: Dictionary = MatchManager.combatants[MatchManager.local_id]
	c["skin"] = "eclipse"
	var far := actor("attack", PERCH, -90.0, "peregrine", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, NEST + Vector3(0, 2.0, 0)), "veto")
	reach = 0.62
	eyes(NEST, 90.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		gaze(i, [[-1.0, at(far, 0.2)], [0.0, at(far, 0.35)], [0.75, at(far, 1.05)], [1.25, at(far, 1.54)], [3.0, at(far, 1.52)]], t)
		i.ads = true)
	await take("scope_up", 1.8, Callable(), 1.0)
	c["skin"] = "veto"

# ------------------------------------------------------------------------------------------------ gap

## A man on the edge of a roof, the town at his feet. Down there something glints. "You're not. Move!" He moves.
func edge() -> void:
	await town()
	var st := {}
	actor("attack", PERCH, -90.0, "peregrine", func(t: float, b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, NEST + Vector3(0, 2.6, 0))
		i.forward = 1.0 if t > 1.1 else 0.0
		if t > 1.16:
			i.jump_pressed = first(st, "jump")
			if i.jump_pressed:
				b.vx = 6.5
			i.jump = true, "veto")
	var spark := MeshInstance3D.new()
	spark.mesh = QuadMesh.new()
	spark.mesh.size = Vector2(5.0, 5.0)
	var flare := ShaderMaterial.new()
	flare.shader = Shader.new()
	flare.shader.code = GLINT
	spark.material_override = flare
	prop(spark)
	spark.global_position = NEST + Vector3(-0.8, 1.6, 0)
	shoot([[0.0, Vector3(-17.3, 8.72, -7.2), Vector3(-7, 7.5, -4.9), 50.0], [1.6, Vector3(-16.1, 8.95, -6.7), Vector3(-6, 7.5, -4.8), 54.0]], 0.35)
	await take("edge", 1.9, func(m: float) -> void:
		flare.set_shader_parameter("power", smoothstep(0.50, 0.62, m) * smoothstep(1.15, 0.72, m)))

const GLINT := "
shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, fog_disabled, depth_draw_never;
uniform float power = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float star = exp(-abs(p.y) * 60.0) * exp(-abs(p.x) * 3.5) + 0.5 * exp(-abs(p.x) * 70.0) * exp(-abs(p.y) * 7.0);
	float core = exp(-d * d * 420.0) * 3.0 + 0.10 * exp(-d * 7.0);
	ALBEDO = vec3(1.0, 0.93, 0.80) * (star + core) * power * 3.0 * smoothstep(1.0, 0.7, d);
}
"

# ------------------------------------------------------------------------------------------------ drop

## He goes off the roof as a round breaks the edge under him, and over the camera.
func leap() -> void:
	await town()
	prune(Vector3(-8.6, 0, -11.2), 7.0)
	var st := {}
	var id := actor("attack", PERCH + Vector3(0, 0, 0.2), -90.0, "peregrine", func(t: float, b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(9, _eye.y - 1.2, -5.2))
		i.forward = 1.0 if t > -0.56 else 0.0
		i.sprint = true
		if t > -0.54:
			i.jump_pressed = first(st, "jump")
			i.jump = since(st, "jump") < 0.1
		if since(st, "jump") > 0.03 and first(st, "low"):
			b.vx = 8.0
			b.vy = 4.6
		if t > -0.26:
			i.jump_pressed = i.jump_pressed or first(st, "boost")
			i.jump = since(st, "boost") < 0.34, "veto")
	shoot([[0.0, Vector3(-6.6, 5.4, -3.9), Vector3(-11.5, 9.4, -5.4), 42.0], [0.5, Vector3(-6.5, 5.4, -3.9), Vector3(-8, 9.4, -5.4), 62.0], [1.6, Vector3(-6.2, 5.3, -3.7), Vector3(-6, 9.4, -5.4), 68.0]], 0.8)
	follow(id, Vector3(0.4, 0.8, 0), 0.9, 13.0)
	await take("leap", 1.8, func(m: float) -> void:
		if m > 0.0 and first(st, "crack"):
			var chip := Vector3(-13.25, 7.5, -4.9)
			var from := NEST + Vector3(0, 1.6, 0)
			var miss := MatchManager.get_view_pos(id) + Vector3(-0.5, 1.5, -0.5)
			fx()._tracer(from, from + (miss - from) * 3.0, Color(1.0, 0.66, 0.26), 130.0, 0.05, false)
			var out := Vector3(0.7, 0.75, 0.1)
			fx().pools.burst(FXPools.CHUNK, 26, chip, out, 0.6, 2.0, 8.0, Color(0.62, 0.56, 0.47), 0.015, 0.05)
			fx().pools.burst(FXPools.DUST, 10, chip, out, 0.6, 1.0, 4.0, Color(0.80, 0.73, 0.62, 0.6), 0.12, 0.34)
			fx().pools.burst(FXPools.SPARK, 8, chip, out, 0.5, 6.0, 16.0, Color(1.0, 0.8, 0.5), 0.010, 0.02), 1.2, 0.8)

## The run both cameras of the next shot see: down the stair street, along the tiles, off them.
func _tiles(st: Dictionary, b: MoveBody, i: MoveInput, kick: float) -> void:
	i.sprint = true
	i.forward = 1.0
	i.yaw = _dir_to(_eye, Vector3(-3.78, _eye.y, maxf(b.pz + 1.6, 19.0))).x
	i.pitch = 0.0
	if b.pz > 16.4:
		i.jump_pressed = first(st, "jump")
	if b.pz > kick and b.state in [MoveBody.WALLRUN_LEFT, MoveBody.WALLRUN_RIGHT] and first(st, "kick"):
		i.jump_pressed = true

## Along the tiles into the sun, off them, half round in the air, and the man who came after him.
func wall_fp() -> void:
	await town()
	light({"shade": 1.9 if upright() else 1.15, "sun": 1.1}) # out of the sun into the shade, faster than an eye opens
	var st := {}
	var foe := actor("defense", Vector3(0.6, 3.2, 3.6), 180.0, "peregrine", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		if go(i, Vector3(-0.3, 1.6, 18.0)):
			face(i, _where_is_he())
			i.ads = true, "tundra")
	reach = 0.55
	eyes(Vector3(-3.2, 1.6, 12.9), 180.0, "merlin", func(t: float, b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		_tiles(st, b, i, 23.6)
		if st.has("kick"):
			var gone := since(st, "kick")
			var to := _dir_to(_eye, at(foe, 1.48))
			var u := clampf(gone / 0.36, 0.0, 1.0)
			u = u * u * (3.0 - 2.0 * u)
			i.yaw = lerp_angle(PI, to.x, u)
			i.pitch = lerpf(0.0, to.y, u)
			i.forward = 0.0
			i.jump_pressed = i.jump_pressed or (gone > 0.12 and first(st, "lift"))
			i.jump = st.has("lift") and since(st, "lift") < 0.4
			i.ads = gone > 0.16 and gone < 0.78
			i.fire_pressed = gone > 0.56 and first(st, "fire"))
	await take("wall_fp", 2.8, func(_m: float) -> void: _sure(st, foe, "merlin", {"quickscope": true, "headshot": true, "midair": true}), 0.5)

func _where_is_he() -> Vector3:
	return MatchManager.get_view_pos(MatchManager.local_id) + Vector3(0, 1.4, 0)

## A shot that the script fired lands, whatever the wind did to it.
func _sure(st: Dictionary, victim: String, weapon: String, style: Dictionary, killer: String = "", key: String = "fire") -> void:
	if st.has(key) and since(st, key) > 0.06 and MatchManager.combatants[victim]["alive"] and not st.has(key + "!"):
		st[key + "!"] = true
		strike(killer if killer != "" else MatchManager.local_id, victim, weapon, "head", style)

func wall_out() -> void:
	await town()
	var st := {}
	var id := actor("attack", Vector3(-3.2, 1.6, 12.9), 180.0, "merlin", func(_t: float, b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		_tiles(st, b, i, 28.0), "veto")
	shoot([[0.0, Vector3(0.6, 0.7, 28.6), Vector3(-4.0, 3.0, 20), 44.0], [1.6, Vector3(0.9, 0.6, 29.4), Vector3(-3.8, 3.2, 27), 50.0]], 0.8)
	follow(id, Vector3(0, 1.0, 0.5), 0.9, 12.0)
	await take("wall_out", 1.6, Callable(), 1.0)

## One shot of the match from the ground: she leaves the other roof, thrusters lit. The last thing that moves at full speed.
func nemesis() -> void:
	await town()
	var st := {}
	var id := actor("defense", Vector3(17.6, 6.4, -7.9), 90.0, "peregrine", func(t: float, b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(-12, _eye.y - 0.4, -6.0))
		i.forward = 1.0
		i.sprint = t < 0.0
		if t > -0.10:
			i.jump_pressed = first(st, "jump")
			i.jump = true
		if since(st, "jump") > 0.16:
			i.jump_pressed = i.jump_pressed or first(st, "boost"), "eclipse")
	shoot([[0.0, Vector3(8.6, 7.7, -6.3), Vector3(16, 8.6, -7.8), 40.0], [1.0, Vector3(8.3, 7.6, -6.2), Vector3(15, 9.6, -7.8), 42.0]], 0.8)
	follow(id, Vector3(0, 0.9, 0), 0.7, 10.0)
	await take("nemesis", 1.0, Callable(), 0.9)

## The port: along the containers under the cranes, off them, over the lens.
func freight() -> void:
	await town("freight", Vector3(0, 0.1, 31))
	var st := {}
	var id := actor("attack", Vector3(-8.85, 0.05, -10.5), 180.0, "merlin", func(_t: float, b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.sprint = true
		i.forward = 1.0
		i.yaw = _dir_to(_eye, Vector3(-9.6 if b.pz > -2.4 else -8.9, _eye.y, b.pz + 1.8)).x
		if b.pz > -3.4:
			i.jump_pressed = first(st, "jump")
		if b.pz > 4.8 and b.state in [MoveBody.WALLRUN_LEFT, MoveBody.WALLRUN_RIGHT] and first(st, "kick"):
			i.jump_pressed = true
		if st.has("kick"):
			i.yaw = _dir_to(_eye, Vector3(-7.6, _eye.y, 20)).x
			i.jump_pressed = i.jump_pressed or (since(st, "kick") > 0.14 and first(st, "lift")), "veto")
	shoot([[0.0, Vector3(-8.1, 0.62, 10.2), Vector3(-7.4, 4.0, -2), 58.0], [1.6, Vector3(-8.0, 0.55, 9.9), Vector3(-7.6, 5.4, -2), 68.0]], 0.7)
	follow(id, Vector3(0, 1.0, 0), 0.6, 12.0)
	await take("freight", 2.0, Callable(), 1.25)

## The citadel: off the bales, the great dish behind her. The film slows while she is up there, and she shoots.
func sandgate() -> void:
	await town("sandgate", Vector3(0, 0.1, 61))
	var st := {}
	var id := actor("defense", Vector3(-1.5, 1.75, -37.9), 180.0, "peregrine", func(t: float, b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(1.2, _eye.y - 1.2, -20))
		i.forward = 1.0 if t > -0.5 else 0.0
		i.sprint = not st.has("jump")
		if b.pz > -34.6:
			i.jump_pressed = first(st, "jump")
			i.jump = true
		if since(st, "jump") > 0.16:
			i.jump_pressed = i.jump_pressed or first(st, "boost")
		i.ads = since(st, "jump") > 0.26
		i.fire_pressed = since(st, "jump") > 0.52 and first(st, "fire"), "tundra")
	var x := 0.2 if upright() else 2.4 # the narrow picture stands right under her way
	shoot([[0.0, Vector3(x, 0.6, -26.6), Vector3(0.6, 5.4, -37), 50.0], [1.6, Vector3(x - 0.3, 0.55, -27.0), Vector3(0.4, 6.2, -37), 54.0]], 0.5)
	follow(id, Vector3(0, 1.2, 0), 0.5, 9.0)
	await take("sandgate", 2.0, func(_m: float) -> void:
		if since(st, "fire") > 0.05 and first(st, "clear"): # what is left of the smoke would hang in the sky as white dots
			fx().clear_all()
		if since(st, "jump") > 0.30 and first(st, "slow"):
			slow(0.4), 1.05)

## He slips behind a pillar. The pillar does not help.
func bang_a() -> void:
	await town()
	var st := {}
	var foe := actor("defense", Vector3(-30.9, 0, 7.6), 0.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		if t < -0.12:
			face(i, _where_is_he())
		elif go(i, Vector3(-34.15, 0, 9.1)):
			face(i, _where_is_he())
			i.crouch = true, "tundra")
	eyes(Vector3(-31.6, 0, 21.0), 0.0, "harrier", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		gaze(i, [[-0.6, at(foe, 1.25)], [0.32, at(foe, 1.25)], [0.62, Vector3(-33.66, 1.10, 10.4), "flick"], [3.0, Vector3(-33.64, 1.12, 10.4)]], t)
		i.ads = t > -0.75
		i.fire_pressed = t > 0.8 and first(st, "fire"))
	await take("bang_a", 1.4, func(_m: float) -> void: _sure(st, foe, "harrier", {"wallbang": true}), 1.2)

## The other side of that pillar.
func bang_b() -> void:
	await town()
	var st := {}
	var foe := actor("defense", Vector3(-33.62, 0, 9.35), 0.0, "peregrine", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.yaw = PI + 0.35
		i.pitch = -0.1, "tundra")
	var gun := actor("attack", Vector3(-33.3, 0, 23.5), 0.0, "harrier", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(-33.6, 1.3, 9.4))
		i.ads = true, "diesel")
	shoot([[0.0, Vector3(-32.2, 1.25, 6.7), Vector3(-33.6, 1.32, 10.0), 44.0], [1.4, Vector3(-32.0, 1.05, 6.4), Vector3(-33.4, 0.95, 9.2), 48.0]], 1.0)
	await take("bang_b", 1.4, func(m: float) -> void:
		if m > 0.02 and first(st, "fire"):
			var hole := Vector3(-33.64, 1.32, 10.02)
			var out := Vector3(0.10, 0.06, -1.0)
			strike(gun, foe, "harrier", "chest", {"wallbang": true}, Vector3(0.25, 0.25, -1.0))
			fx().exit_puff(hole, Vector3(0, 0, -1), "stone", out)
			fx().pools.burst(FXPools.CHUNK, 46, hole, out, 0.75, 3.0, 13.0, Color(0.62, 0.56, 0.47), 0.02, 0.075)
			fx().pools.burst(FXPools.DUST, 24, hole, out, 0.7, 1.5, 8.0, Color(0.78, 0.71, 0.60, 0.7), 0.16, 0.5)
			fx().pools.burst(FXPools.SPARK, 14, hole, out, 0.5, 8.0, 22.0, Color(1.0, 0.8, 0.5), 0.012, 0.024)
			fx().light(hole + out * 0.4, Color(1.0, 0.82, 0.6), 7.0, 5.0, 0.09)
			slow(0.55), 1.0)

## Looking the wrong way. Then not.
func quick() -> void:
	await town()
	var st := {}
	var foe := actor("defense", Vector3(-0.4, 3.2, -19.0), 180.0, "merlin", func(t: float, b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, _where_is_he())
		i.forward = 1.0 if _eye.distance_to(_where_is_he()) > 6.2 else 0.0
		i.sprint = true, "tundra")
	reach = 0.62
	eyes(Vector3(-5.0, 3.2, -8.6), -90.0, "merlin", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		gaze(i, [[-1.0, Vector3(6, 4.7, -7.0)], [0.10, Vector3(6, 4.7, -7.6), "flick"], [0.30, at(foe, 1.47)], [3.0, at(foe, 1.47)]], t)
		i.right = -0.5
		i.ads = t > 0.10 and t < 0.62
		i.fire_pressed = t > 0.40 and first(st, "fire"))
	await take("quick", 1.4, func(_m: float) -> void: _sure(st, foe, "merlin", {"quickscope": true, "headshot": true}), 1.0)

## Down on the stones: a canister comes bouncing at the lens. White.
func flash() -> void:
	await town()
	var st := {}
	var id := actor("attack", Vector3(7.0, 3.2, -9.4), 90.0, "merlin", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(-2.6, 4.6, -10.6))
		i.forward = 1.0 if t > 0.5 else 0.0
		if once(-0.14):
			i.throw_grenade = "flash", "nitro")
	var can := func() -> Vector3:
		for g: Dictionary in MatchManager.grenades:
			if g["type"] == "flash":
				return g["pos"]
		return MatchManager.get_view_pos(id) + Vector3(0, 1.5, 0)
	ride(func(m: float) -> Array:
		var c: Vector3 = can.call()
		var from := Vector3(-2.6, 3.36, -10.6)
		focus(clampf(from.distance_to(c), 0.5, 9.0), 0.08, 0.6)
		return [m, from, Vector3(3.0, lerpf(3.85, 3.5, smoothstep(0.7, 1.4, m)), -10.0).lerp(c, 0.35), 40.0], 0.4)
	await take("flash", 1.7, func(_m: float) -> void:
		for g: Dictionary in MatchManager.grenades:
			if g["type"] == "flash" and not st.has("aim"):
				st["aim"] = true
				var from: Vector3 = g["pos"]
				g["vel"] = Vector3((2.0 - from.x) / 0.62, 3.6, (-10.05 - from.z) / 0.62), 1.0)

## Out of their own smoke, the sun behind it.
func smoke() -> void:
	await town()
	var st := {}
	for k in 3:
		actor("attack", Vector3([-6.6, -7.8, -7.4][k], 3.2, [-9.2, -10.3, -8.0][k]), -90.0, ["peregrine", "merlin", "kestrel"][k], func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
			face(i, Vector3(12, 4.7, [-9.4, -11.2, -8.4][k]))
			i.pitch = 0.0
			i.forward = 1.0 if t > -0.55 else 0.0
			i.sprint = true, ["veto", "diesel", "vertigo"][k])
	shoot([[0.0, Vector3(9.4, 3.55, -9.9), Vector3(0, 4.7, -9.2), 36.0], [1.6, Vector3(9.0, 3.5, -9.8), Vector3(0, 4.9, -9.2), 38.0]], 0.7)
	await take("smoke", 1.8, func(m: float) -> void:
		if m > -2.4 and first(st, "pop"):
			pop("smoke", Vector3(-1.6, 3.4, -9.4)), 2.6, 0.85)

## A bottle in the dry grass.
func molly() -> void:
	await town()
	actor("attack", Vector3(-31.3, 3.2, 3.2), 0.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.yaw = -0.03
		i.pitch = -0.2
		i.forward = -0.6 if t > 0.5 else 0.0
		if once(0.24):
			i.throw_grenade = "molly", "diesel")
	shoot([[0.0, Vector3(-30.3, 3.65, -12.0), Vector3(-31.0, 4.5, 0), 38.0], [1.8, Vector3(-30.2, 3.6, -11.2), Vector3(-30.8, 4.7, 0), 44.0]], 0.7)
	await take("molly", 1.8, Callable(), 1.0)

# ------------------------------------------------------------------------------------------------ rise

## Beside the Kite as it banks over the roofs.
func kite() -> void:
	await town()
	var st := {"p": Vector3.INF}
	ride(func(m: float) -> Array:
		var p := Vector3.ZERO
		for s: Dictionary in fx()._streaks:
			p = (s["node"] as Node3D).global_position
		var a := atan2(p.z + 5.0, p.x)
		var ahead := Vector3(-sin(a), 0, cos(a))
		var out := Vector3(cos(a), 0, sin(a))
		return [m, p - ahead * (3.4 - 0.4 * m) + out * 1.0 + Vector3(0, 0.85, 0), p + ahead * 2.0 - out * 1.2 - Vector3(0, 0.9, 0), 52.0, -8.0], 0.5)
	await take("kite", 1.8, func(_m: float) -> void:
		if first(st, "up"):
			fx().streak("kite", Vector3(0, 3.2, -5), "attack"), 2.3)

## Stoop: faster than the camera, along the quay.
func stoop() -> void:
	await town()
	var st := {}
	var id := actor("attack", Vector3(-15.0, 0, 49.7), -90.0, "merlin", func(t: float, b: MoveBody, i: MoveInput, c: Dictionary) -> void:
		face(i, Vector3(b.px + 6.0, _eye.y, 49.9))
		i.pitch = 0.0
		i.forward = 1.0
		i.sprint = true
		c["streaks"] = ["stoop"]
		if t > 0.05 and first(st, "stoop"):
			i.use_streak = "stoop"
		if b.px > 1.2:
			i.crouch = since(st, "slide") < 0.5
			i.crouch_pressed = first(st, "slide")
		if since(st, "slide") > 0.42:
			i.jump_pressed = first(st, "jump")
		if since(st, "jump") > 0.16:
			i.jump_pressed = i.jump_pressed or first(st, "boost")
			i.jump = since(st, "boost") < 0.6, "veto")
	ride(func(m: float) -> Array:
		var p := MatchManager.get_view_pos(id)
		var x: float = st.get("x", p.x)
		x = minf(p.x, maxf(x, p.x - 1.4 - 1.2 * maxf(m, 0.0)))
		st["x"] = x
		return [m, Vector3(x + 0.7, 0.85, 53.4), Vector3(lerpf(x, p.x, 0.7) + 0.3, lerpf(1.3, p.y + 1.0, 0.6), p.z), 58.0, -2.0], 0.9)
	await take("stoop", 1.8, Callable(), 1.0)

## Eyrie: they are behind a wall. They are not hidden.
func eyrie() -> void:
	await town()
	var st := {}
	var foe := ""
	for k in 2:
		var id := actor("defense", [Vector3(-16.0, 3.2, -4.15), Vector3(-17.4, 3.2, -8.0)][k], -90.0, "merlin", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
			i.yaw = -PI * 0.5 + 0.5 * sin(t * 1.6 + k), ["tundra", "auditor"][k])
		foe = id if k == 0 else foe
	reach = 0.8
	eyes(Vector3(-5.4, 3.2, -8.4), 90.0, "harrier", func(t: float, _b: MoveBody, i: MoveInput, c: Dictionary) -> void:
		c["streaks"] = ["eyrie"]
		if t > 0.0 and first(st, "eyrie"):
			i.use_streak = "eyrie"
		gaze(i, [[-1.0, Vector3(-14, 4.6, -8.4)], [0.35, Vector3(-14, 4.6, -7.6)], [0.85, at(foe, 1.3)], [3.0, at(foe, 1.3)]], t)
		i.ads = t > 0.45
		i.fire_pressed = t > 1.18 and first(st, "fire"))
	await take("eyrie", 1.8, func(_m: float) -> void: _sure(st, foe, "harrier", {"wallbang": true}), 1.0)

## The bomb goes down in the market hall.
func plant() -> void:
	await town()
	var id := actor("attack", Vector3(-30.2, 3.2, -24.6), 150.0, "merlin", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.yaw = deg_to_rad(150.0)
		i.pitch = -0.5
		i.interact = true, "diesel")
	MatchManager.combatants[id]["has_bomb"] = true
	MatchManager.bomb["status"] = "carried"
	MatchManager.bomb["carrier_id"] = id
	shoot([[0.0, Vector3(-31.55, 3.36, -22.9), Vector3(-30.35, 3.78, -24.3), 42.0], [1.4, Vector3(-31.35, 3.34, -22.95), Vector3(-30.35, 3.8, -24.3), 38.0]], 0.4)
	focus(1.75, 0.07, 0.6)
	await take("plant", 1.4, Callable(), 2.2)

## Under the arcade on his back, past the lens.
func slide() -> void:
	await town()
	var st := {}
	var id := actor("attack", Vector3(-31.9, 0, 6.9), 180.0, "merlin", func(t: float, b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(-31.75, 1.0, 24))
		i.forward = 1.0
		i.sprint = true
		if b.pz > 12.4:
			i.crouch = true
			i.crouch_pressed = first(st, "slide")
		i.fire_pressed = since(st, "slide") > 0.3 and first(st, "fire"), "vertigo")
	shoot([[0.0, Vector3(-30.95, 0.42, 19.6), Vector3(-31.8, 0.9, 12), 44.0], [1.2, Vector3(-30.95, 0.4, 19.9), Vector3(-31.7, 0.7, 14), 46.0]], 0.9)
	follow(id, Vector3(0, 0.6, 0.3), 0.75, 12.0)
	await take("slide", 1.4, Callable(), 0.9)

## The sniper on the roof did not look behind him.
func knife() -> void:
	await town()
	light({"exposure": 1.2, "shade": 0.95})
	var st := {}
	GameConfig.finishes = {"knife": "ember"}
	var foe := actor("defense", Vector3(-14.1, 6.4, -5.7), -90.0, "harrier", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(12, 5.0, -4))
		i.ads = true, "tundra")
	eyes(Vector3(-20.6, 6.4, -4.9), -90.0, "merlin", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		if once(-1.15):
			i.select_slot = "melee"
		face(i, at(foe, 1.42).call())
		var near := Vector2(_eye.x + 14.1, _eye.z + 5.7).length()
		i.forward = 1.0 if t > -0.40 and near > 1.15 else 0.0
		i.sprint = near > 2.4
		i.fire_pressed = near < 2.05 and first(st, "fire"))
	await take("knife", 1.4, func(_m: float) -> void:
		if since(st, "fire") > 0.08:
			_sure(st, foe, "knife", {"melee": true}), 1.4)

func noscope() -> void:
	await town()
	light({"exposure": 1.55, "shade": 1.2})
	var st := {}
	GameConfig.finishes = {"merlin": "ember"}
	var foe := actor("defense", Vector3(-28.6, 3.2, -6.6), 90.0, "merlin", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, _where_is_he())
		i.right = -0.8, "auditor")
	eyes(Vector3(-36.4, 3.2, 0.6), -60.0, "merlin", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, at(foe, 1.38).call())
		i.forward = 1.0
		i.right = 0.5
		i.sprint = t < 0.0
		i.jump_pressed = once(-0.42) or once(-0.18)
		i.jump = t > -0.18 and t < 0.35
		i.fire_pressed = t > 0.38 and first(st, "fire"))
	await take("noscope", 1.3, func(_m: float) -> void: _sure(st, foe, "merlin", {"noscope": true, "midair": true}), 1.0)

## One against three, at the generator: a beat for each.
func triple() -> void:
	await town()
	var st := {}
	var foes: Array[String] = []
	for k in 3:
		foes.append(actor("defense", [Vector3(33.2, 3.2, -14.2), Vector3(36.0, 3.2, -11.0), Vector3(30.6, 3.2, -17.4)][k], 0.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
			face(i, _where_is_he())
			i.forward = 1.0
			i.sprint = t < [0.0, 0.3, 0.6][k]
			i.right = [0.5, -0.6, 0.4][k], ["tundra", "auditor", "radar"][k]))
	reach = 0.7
	eyes(Vector3(34.4, 3.2, -33.0), 180.0, "kestrel", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		gaze(i, [[-1.0, at(foes[0], 1.2)], [0.0, at(foes[0], 1.3)], [0.25, at(foes[0], 1.45), "flick"], [0.42, at(foes[0], 1.45), "flick"], [0.68, at(foes[1], 1.45), "flick"], [0.84, at(foes[1], 1.45), "flick"],
			[1.10, at(foes[2], 1.45)], [3.0, at(foes[2], 1.45)]], t)
		i.ads = t > -0.35
		i.right = -0.4 if t < 0.2 else 0.0
		i.fire_pressed = (t > 0.38 and first(st, "f0")) or (t > 0.80 and first(st, "f1")) or (t > 1.22 and first(st, "f2")))
	await take("triple", 2.0, func(_m: float) -> void:
		for k in 3:
			_sure(st, foes[k], "kestrel", {"headshot": true}, "", "f%d" % k), 1.0)

# ------------------------------------------------------------------------------------------------ the five new ones

## Through the player's eyes, somewhere in the town: out comes the weapon at the start, then whatever `keys` does with it.
func _flex(shot: String, gun: String, secs: float, pre: float, here: Vector3, foe_at: Vector3, finish: String, keys: Callable, scale := 1.0, lit := {}) -> void:
	await town()
	light(lit)
	var st := {}
	var foe := actor("defense", foe_at, 0.0, "merlin", func(_t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, _where_is_he()), "tundra")
	GameConfig.finishes = {gun: finish}
	eyes(here, rad_to_deg(_dir_to(here, foe_at).x), "peregrine", func(t: float, b: MoveBody, i: MoveInput, c: Dictionary) -> void:
		face(i, at(foe, 1.38).call())
		keys.call(st, t, b, i, c))
	await take(shot, secs, func(_m: float) -> void:
		if first(st, "out"):
			MatchManager.give_weapon(MatchManager.local_id, gun)
			player.refresh_weapon_view()
		_sure(st, foe, gun, {"headshot": true}), pre, scale)

## The limbs snap open, the bolt is on the string, the string sings.
func virote() -> void:
	await _flex("virote", "virote", 1.4, 0.15, Vector3(-9, 0, 51), Vector3(-2.2, 0, 49.6), "ember", func(st: Dictionary, t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.ads = t > 0.50
		i.fire_pressed = t > 0.78 and first(st, "fire"))

## The same bolt from the other end: into the tiles, a hand from his face.
func virote_wall() -> void:
	await town()
	light({"exposure": 1.3, "shade": 0.95})
	var st := {}
	actor("defense", Vector3(-3.2, 3.2, -27.3), 90.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.yaw = PI * 0.5 + 0.3 * sin(t * 1.3) - 1.5 * smoothstep(0.50, 0.68, t)
		i.right = 0.6 if t > 0.46 and t < 0.62 else 0.0, "tundra")
	actor("attack", Vector3(1.6, 3.2, -14.0), 0.0, "virote", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(-3.78, 4.72, -28.0))
		i.ads = true
		i.fire_pressed = t > 0.3 and first(st, "fire"), "veto")
	shoot([[0.0, Vector3(-4.9, 4.62, -26.2), Vector3(-3.45, 4.72, -27.5), 34.0], [1.2, Vector3(-4.75, 4.62, -26.3), Vector3(-3.55, 4.72, -27.6), 31.0]], 0.5)
	focus(1.9, 0.08, 0.6)
	await take("virote_wall", 1.2, Callable(), 0.9)

## Swung round once on its lever, shut, fired.
func acor() -> void:
	await _flex("acor", "acor", 1.4, 0.0, Vector3(2.9, 0.8, 21.6), Vector3(-1.2, 1.6, 15.2), "gilt", func(st: Dictionary, t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.fire_pressed = t > 0.56 and first(st, "fire"), 0.8, {"exposure": 1.4, "shade": 1.25})

func brecha() -> void:
	await _flex("brecha", "brecha", 1.4, 0.9, Vector3(39.0, 4.0, -8.2), Vector3(39.3, 4.0, -15.6), "carbon", func(st: Dictionary, t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.forward = 1.0 if t < 0.0 else 0.0
		i.sprint = t < -0.45
		i.fire_pressed = t > 0.02 and first(st, "fire"))

## Two shots, broken open, two shells out, shut with a flick.
func estalo() -> void:
	await _flex("estalo", "estalo", 2.0, 0.8, Vector3(-33.5, 3.2, -15.6), Vector3(-31.8, 3.2, -21.2), "gilt", func(st: Dictionary, t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.fire_pressed = (t > -0.36 and first(st, "one")) or (t > 0.0 and first(st, "fire"))
		i.reload = t > 0.22)

## Down in the wine cellar. The rails glow, then the shot.
func fagulha() -> void:
	await _flex("fagulha", "fagulha", 1.4, 0.6, Vector3(20.2, -1.0, 1.0), Vector3(20.0, -1.0, -6.5), "ember", func(st: Dictionary, t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		i.fire_pressed = t > -0.12 and first(st, "press")
		i.fire = t > -0.12 and t < 0.46
		if t > 0.46:
			first(st, "fire"), 1.0, {"exposure": 1.25})

# ------------------------------------------------------------------------------------------------ breath

const MUZZLE := Vector3(-12.6, 7.9, -5.6)

## The trigger, the flash, and the round leaves at full speed. Then time stops, and it hangs there turning.
func bullet_a() -> void:
	await town()
	var st := {}
	var id := actor("attack", Vector3(-13.75, 6.4, -5.6), -90.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(20, 7.9, -5.6))
		i.ads = true
		i.fire_pressed = t > 0.40 and first(st, "fire"), "veto")
	await frames(3)
	detail(id)
	var round: Node3D = prop(load("res://scripts/trailer/Bullet.gd").new())
	round.basis = Basis(Vector3.UP, -PI * 0.5)
	round.scale = Vector3.ONE * 2.0
	round.visible = false
	MatchManager.shot_fired.connect(func(_i: String, _w: String, _a: Vector3, _b: Vector3, _d: Dictionary) -> void: st["off"] = clock(), CONNECT_ONE_SHOT)
	shoot([[0.0, Vector3(-11.55, 7.98, -7.0), Vector3(-13.1, 7.93, -5.55), 36.0], [0.45, Vector3(-11.5, 7.96, -6.95), Vector3(-12.95, 7.92, -5.55), 34.0], [2.2, Vector3(-11.74, 7.90, -6.12), Vector3(-12.53, 7.90, -5.68), 33.0]], 0.2)
	focus(2.2, 0.08, 0.5)
	await take("bullet_a", 2.2, func(m: float) -> void:
		if since(st, "off") > 0.012 and first(st, "slow"):
			slow(0.12)
			st["m"] = m
			st["at"] = on_gun(id, Vector3(0, 0.058, -0.90))
		if not st.has("m"):
			return
		var gone: float = m - float(st["m"])
		if gone > 0.24 and first(st, "clear"): # the puff behind the flash: this close it is a white ball in the middle of the picture
			fx().clear_all()
		slow(0.12 if gone < 0.13 else (0.6 if gone < 0.45 else 0.03))
		var far := 0.30 * (1.0 - exp(-15.0 * gone)) + 0.05 * gone
		round.visible = true
		round.global_position = (st["at"] as Vector3) + Vector3(far, 0, 0)
		round.call("turn", far * 5.0, far)
		focus(lerpf(2.2, mount.global_position.distance_to(round.global_position), smoothstep(0.05, 0.7, gone)), 0.09, 0.6), 1.0)

## Across the square, through the pigeons. Nothing makes a sound.
func bullet_b() -> void:
	await town()
	var round: Node3D = prop(load("res://scripts/trailer/Bullet.gd").new())
	round.basis = Basis(Vector3.UP, -PI * 0.5)
	round.scale = Vector3.ONE * 1.5
	var flock := birds()
	var path := func(m: float) -> Vector3: return Vector3(-7.0 + 4.2 * m, 7.75, -5.6)
	for k in 11:
		var x: float = [-6.1, -5.2, -4.4, -3.7, -2.9, -2.2, -1.2, -0.4, 0.6, 1.6, 2.6][k]
		var y: float = [0.42, -0.30, 0.55, -0.16, 0.24, -0.5, 0.34, -0.25, 0.6, 0.12, -0.4][k]
		var z: float = [0.55, 0.42, 1.1, 0.34, 0.30, 0.85, 0.5, 0.62, 0.35, 0.9, 0.4][k]
		flock.flying(Vector3(x, 7.75 + y, -5.6 + z), Vector3(-1.5 - 0.6 * sin(k * 2.0), 1.6 + sin(k * 1.3), 5.0 - 2.0 * cos(k * 1.7)), k * 1.37)
	ride(func(m: float) -> Array:
		var p: Vector3 = path.call(m)
		return [m, p + Vector3(0.10 - 0.05 * m, 0.035 + 0.012 * m, -0.27), p + Vector3(-0.012 + 0.02 * m, 0.012, 0), 40.0, 4.0 - 2.0 * m], 0.12)
	focus(0.3, 0.10, 0.9)
	await take("bullet_b", 2.6, func(m: float) -> void:
		round.global_position = path.call(m)
		round.call("turn", m * 1.6, 4.2 * m)
		flock.pose(T), 0.6, 0.02)

## The woman it is meant for, in the air over the other roof. It gets there.
func bullet_c() -> void:
	await town()
	var st := {}
	var foe := actor("defense", Vector3(15.8, 6.4, -7.9), 90.0, "peregrine", func(t: float, _b: MoveBody, i: MoveInput, _c: Dictionary) -> void:
		face(i, Vector3(-12, 8.4, -6.6))
		i.jump_pressed = (t > -0.62 and first(st, "jump")) or (t > -0.36 and first(st, "boost"))
		i.jump = st.has("boost"), "eclipse")
	await frames(3)
	detail(foe)
	var round: Node3D = prop(load("res://scripts/trailer/Bullet.gd").new())
	round.basis = Basis(Vector3.UP, -PI * 0.5)
	round.scale = Vector3.ONE * 2.6
	var chest := func() -> Vector3: return MatchManager.get_view_pos(foe) + Vector3(0, 1.34, 0.02)
	ride(func(m: float) -> Array:
		var c: Vector3 = chest.call()
		var u := clampf(m / 1.1, 0.0, 1.0) # it gets there on the cut, not before
		var p := c + Vector3(-lerpf(3.8, 0.10, 0.35 * u + 0.65 * u * u * u), 0.10 * u * u, 0)
		round.global_position = p
		round.call("turn", m * 1.6, 4.2 * m)
		focus(lerpf(0.5, 3.0, smoothstep(0.1, 0.5, m)), 0.09, 0.8)
		lens.dof_blur_near_enabled = false
		return [m, p + Vector3(-0.31, 0.055, -0.06 if upright() else -0.115), c + Vector3(0, lerpf(0.02, 0.10, u), -0.02), 44.0], 0.08)
	await take("bullet_c", 1.1, func(m: float) -> void:
		if m > 0.0 and first(st, "slow"):
			slow(0.02), 0.8)

# ------------------------------------------------------------------------------------------------ sting

func painting() -> void:
	await town()
	light({"exposure": 0.68, "sun": 1.0, "gold": 0.3})
	paintings(true)
	shoot([[0.0, Vector3(-19.6, 4.35, -6.15), Vector3(-21.67, 4.95, -6.15), 40.0], [4.0, Vector3(-20.35, 4.7, -6.15), Vector3(-21.67, 4.97, -6.15), 38.0]], 0.2)
	await take("painting", 4.0)
