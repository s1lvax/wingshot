extends "res://tests/kit.gd"
## The operators in the third person: the shader and the cloth all eight wear, what a body costs to draw, and the poses that go
## wrong unseen: on a wall, behind a sight, in a boost, with a blade, out of a one-handed run, at every frame rate.

const SHADER := "res://shaders/operator_body.gdshader"
# triangles of a body up close, from 4.5, 9 and 28 metres, and of the one that casts its shadow, as they were before this shader
const TRIS := {
	"veto": [59740, 7466, 3732, 1866, 932], "radar": [59650, 7456, 3728, 1862, 1862], "diesel": [39922, 9980, 4990, 2494, 1246],
	"vertigo": [39700, 9924, 4962, 2480, 1240], "nitro": [39816, 9954, 4976, 2488, 1244], "eclipse": [39924, 9980, 4990, 2494, 1246],
	"tundra": [39918, 9978, 4988, 2494, 1246], "auditor": [39882, 9970, 4984, 2492, 1246],
}

# ------------------------------------------------------------------ what they wear

func test_all_eight_wear_the_shader_in_dry_cloth() -> void:
	var world := _world()
	var roster: Array = UI.OPERATORS["attack"] + UI.OPERATORS["defense"]
	eq(roster.size(), 4, "operators on the two sides")
	for skin: String in roster:
		var av := Avatar.create(world, skin, skin, "attack" if skin in UI.OPERATORS["attack"] else "defense")
		eq(av.skin, skin, "the body made for %s" % skin)
		var m := av._mesh.get_surface_override_material(0) as ShaderMaterial
		if not ok(m != null and m.shader.resource_path == SHADER, "%s wears the operators' shader" % skin):
			continue
		for tex: StringName in [&"albedo_tex", &"normal_tex", &"rm_tex"]:
			ok(m.get_shader_parameter(tex) is Texture2D, "%s has its %s" % [skin, tex])
		for bones: Array in [[&"arm_bones", 4], [&"chest_bones", 2], [&"far_bones", 4], [&"limb_bones", 6], [&"head_bones", 4]]:
			ok(Array(m.get_shader_parameter(bones[0])).slice(0, bones[1]).min() >= 0.0, "%s: every one of its %s is found" % [skin, bones[0]])
		var rough: Vector4 = m.get_shader_parameter(&"rough")
		ok(rough.x < rough.y and rough.z > 0.44 and rough.z < rough.w and rough.w <= 0.95, "%s: its cloth is dry and not all alike: %s" % [skin, str(rough)])
		between(m.get_shader_parameter(&"tone"), 0.6, 1.2, "%s: how bright its kit is" % skin)
		eq(av._mesh.get_instance_shader_parameter(&"team_color"), Avatar.TEAM_COLORS[av.team], "%s wears its side's colour" % skin)
	_done(world)

## A body is lit, fogged and covered by smoke like the wall behind it: whatever would draw it on top or make it shine is not in its shader.
func test_nothing_of_it_shines_through() -> void:
	var code := _bare((load(SHADER) as Shader).code)
	for word: String in ["unshaded", "depth_test_disabled", "depth_draw_never", "depth_prepass", "fog_disabled", "blend_", "ALPHA", "hint_screen", "hint_depth", "hint_normal_rough", "FOG", "DEPTH", "light("]:
		ok(not code.contains(word), "the operators' shader has \"%s\" in it" % word)
	# what the painted parts give off by themselves is a floor for dark rooms, no lamp: under a sixth of the paint, and none from anything else
	var fill := _number(code, "uniform float fill")
	between(fill, 0.05, 0.15, "the least brightness of the paint")
	ok(code.contains("EMISSION = painted * fill * k;") and code.count("EMISSION") == 1, "only paint has a least brightness")
	# the outline is made of colour that takes light, dark enough never to be a glow
	ok(code.count("ALBEDO") == 1 and _number(code, "uniform float rim") <= 0.6, "the outline is part of the body's own colour")
	between(_number(code, "team_color *", 1), 0.2, 0.5, "how deep the outline's tone is")

## The menus wear the same shader with the cloth's shine off: they add to the end of it (MenuPose) and tell it where the back is.
func test_the_menus_can_wear_it() -> void:
	var code := _bare((load(SHADER) as Shader).code)
	eq(code.rfind("void "), code.rfind("void fragment()"), "its last function is the one the menus add to")
	eq(code.substr(code.rfind("}") + 1).strip_edges(), "", "nothing comes after that")
	for name_: String in ["vec3 team_color", "float paint", "vec3 chest_pos", "vec3 back_dir"]:
		ok(code.contains("instance uniform " + name_), "each body has its own \"%s\"" % name_)
	var world := _world()
	var av := Avatar.showcase(world, "radar", UI.team_color("defense"))
	MenuPose.give(av, MenuPose.POSES.keys()[0])
	var worn := (av._mesh.get_surface_override_material(0) as ShaderMaterial)
	ok(worn.shader.resource_path != SHADER and worn.shader.code.contains("float cloth"), "a menu body wears it matte")
	eq(worn.get_shader_parameter(&"rough"), Avatar.CLOTH["radar"][0], "and keeps its cloth")
	eq(av._mesh.get_instance_shader_parameter(&"paint"), 0.5, "with less of the side's colour")
	_done(world)

## The two sides are told apart by hue as much as a teal and an orange can be, wherever the shader puts them.
func test_the_sides_are_far_apart() -> void:
	var a := _lab(Avatar.TEAM_COLORS["attack"])
	var b := _lab(Avatar.TEAM_COLORS["defense"])
	ok(Vector2(a.y - b.y, a.z - b.z).length() > 80.0, "attack and defense are %.0f apart in hue" % Vector2(a.y - b.y, a.z - b.z).length())

## What draws on top of a body, the outline of a revealed one and the thermal sight, goes on over the shader and comes off again.
func test_what_goes_over_a_body_comes_off_again() -> void:
	var world := _world()
	var av := Avatar.create(world, "over", "nitro", "attack")
	var own := av._mesh.get_surface_override_material(0)
	var shader := func() -> String: return (av._mesh.material_overlay as ShaderMaterial).shader.resource_path if av._mesh.material_overlay != null else ""
	av.set_thermal(0.7)
	eq(shader.call(), Avatar.THERMAL_SHADER.resource_path, "seen by the thermal sight")
	av.set_revealed(true)
	eq(shader.call(), Avatar.REVEAL_SHADER.resource_path, "and through a wall")
	av.set_revealed(false)
	eq(shader.call(), Avatar.THERMAL_SHADER.resource_path, "no longer through the wall")
	av.set_thermal(0.0)
	eq(shader.call(), "", "nor by the sight")
	eq(av._mesh.get_surface_override_material(0), own, "what is under it has not changed")
	_done(world)

## The thermal sight sees each of the eight in the shape it is drawn in, thicker than its mesh or with its pack pressed flat. And what goes over a body
## leaves its side's colour alone: of all the values a body has of its own, no two that differ have one number.
func test_what_goes_over_a_body_fits_it() -> void:
	var numbers := func(shader: Shader) -> Dictionary:
		var out := {}
		for line: String in _bare(shader.code).split("instance uniform ").slice(1):
			var what := line.get_slice(";", 0)
			out[what.get_slice(" ", 1)] = int(what.get_slice("instance_index(", 1)) if what.contains("instance_index(") else out.size()      # (without one they are counted)
		return out
	var own: Dictionary = numbers.call(Avatar.BODY_SHADER)
	eq(own.size(), 4, "the values each body has of its own")
	for over: Shader in [Avatar.THERMAL_SHADER, Avatar.REVEAL_SHADER]:
		var theirs: Dictionary = numbers.call(over)
		for what: String in theirs:
			for mine: String in own:
				ok((what == mine) == (theirs[what] == own[mine]), "%s writes its %s (number %d) over the body's %s (number %d)" % [over.resource_path.get_file(), what, theirs[what], mine, own[mine]])
	var world := _world()
	for shader: Shader in [Avatar.BODY_SHADER, Avatar.THERMAL_SHADER]:
		ok(_bare(shader.code).contains("shaped(VERTEX, NORMAL, vec4(BONE_INDICES), BONE_WEIGHTS)"), "%s draws the shape all of them share" % shader.resource_path.get_file())
	var glows := _bare(Avatar.THERMAL_SHADER.code)
	ok(not glows.contains("depth_test_disabled") and not glows.contains("Z_CLIP_SCALE"), "a wall hides the glow")
	between(_number(glows, "at.xyz *="), 0.9995, 0.9999, "how much nearer than the body it is, or a thin wall would not")
	for skin: String in Avatar.SKINS:
		var av := Avatar.create(world, skin, skin, "attack")
		av.set_thermal(1.0)
		var body := av._mesh.get_surface_override_material(0) as ShaderMaterial
		var glow := av._mesh.material_overlay as ShaderMaterial
		for shape: StringName in [&"limb_bones", &"head_bones", &"bulk", &"unit", &"pack_from", &"pack_squash"]:
			eq(glow.get_shader_parameter(shape), body.get_shader_parameter(shape), "%s: the glow has the body's %s" % [skin, shape])
		ok(glow.render_priority > 0, "%s: it is drawn after the smoke" % skin)
	_done(world)

# ------------------------------------------------------------------ what they cost to draw

## In the first two frames of a match its first body is drawn wherever it stands, with each thing that can come over it, so the driver has built all of it
## before anybody meets an enemy. After that it is a body like any other, and nobody else does it again.
func test_the_first_body_warms_up_for_all() -> void:
	var world := _world()
	var was := Avatar._warmed
	Avatar._warmed = false
	var eyes := Avatar.create(world, "own", "radar", "defense", true)
	await _pose([eyes, Avatar.showcase(world, "nitro")], 2)
	ok(not Avatar._warmed, "neither the player's own body nor one in a menu counts")
	var av := Avatar.create(world, "first", "veto", "attack")
	var later := Avatar.create(world, "later", "diesel", "attack")
	av.state.weapon_id = "peregrine"
	later.state.weapon_id = "peregrine"
	var wide := func(of: Avatar) -> Array: return of._model.find_children("*", "GeometryInstance3D", true, false).filter(func(g: GeometryInstance3D) -> bool: return g.custom_aabb.has_point(Vector3(5000, -5000, 5000)))
	var over := [Avatar._glow_cache["veto"], Avatar._reveal_mat, null]
	for k in 3:
		await _pose([av, later], 1)
		var all := av._model.find_children("*", "GeometryInstance3D", true, false).size()
		ok(all > 2, "it has its weapon in its hands")
		eq(wide.call(av).size(), all if k < 2 else 0, "frame %d: what of it is drawn wherever it is" % k)
		eq(av._mesh.material_overlay, over[k], "frame %d: what is over it" % k)
		ok(wide.call(later).is_empty() and later._mesh.material_overlay == null, "frame %d: the next one is let be" % k)
	eq(av._mesh.get_instance_shader_parameter(&"reveal_color"), Color.BLACK, "the outline through walls was too faint to see")
	ok(_bare((Avatar.THERMAL_SHADER as Shader).code).contains("float thermal_strength : instance_index(0) = 0.0;"), "and the thermal sight was at nothing")
	Avatar._warmed = was
	_done(world)

func test_a_body_costs_no_more_to_draw_than_it_did() -> void:
	var world := _world()
	for skin: String in TRIS:
		var av := Avatar.create(world, skin, skin, "attack")
		for k in av._levels.size():
			var mesh := av._levels[k] as ArrayMesh
			ok(mesh.get_surface_count() == 1, "%s, level %d: one surface, one draw" % [skin, k])
			var n := mesh.get_faces().size() / 3
			ok(n <= TRIS[skin][k], "%s, level %d: %d triangles, before %d" % [skin, k, n, TRIS[skin][k]])
		var seen := av._skeleton.find_children("*", "GeometryInstance3D", true, false).filter(func(g: Node) -> bool: return g.is_visible_in_tree())
		eq(seen, [av._mesh, av._shade] as Array, "%s: what is drawn of a body without a weapon" % skin)
	_done(world)

# ------------------------------------------------------------------ how they carry themselves

## Bank, lean and the give of the knees are the same at 30 pictures a second and at 240: what a player sees of another does not depend on the screen.
func test_it_moves_the_same_at_every_frame_rate() -> void:
	var world := _world()
	var seen := {}
	for fps: float in [30.0, 60.0, 144.0, 240.0]:
		Avatar.movie_dt = 1.0 / fps
		var av := Avatar.create(world, "same", "veto", "attack")
		var st := av.state
		st.weapon_id = "peregrine"
		var at := func(sec: float) -> void:
			for i in roundi(sec * fps):
				av.apply(st)
		at.call(0.5)
		st.velocity = Vector3(0, 0, -8)
		st.wall_run = 1
		st.on_floor = false
		at.call(0.2)
		var got: Array[float] = [rad_to_deg(av._roll.x), rad_to_deg(av._lean.x)]
		st.wall_run = 0
		st.velocity = Vector3(0, -9, 0)
		at.call(1.0)
		st.velocity = Vector3.ZERO
		st.on_floor = true
		var deep := 0.0
		for i in roundi(0.5 * fps):
			av.apply(st)
			deep = maxf(deep, av._dip.x * 100.0)
		got.append(deep)
		seen[fps] = got
		note("%3d a second: banks %.1f and leans %.1f degrees after a fifth of a second on a wall, lands %.1f cm deep" % [fps, got[0], got[1], got[2]])
	Avatar.movie_dt = -1.0
	for fps: float in seen:
		for k in 3:
			ok(absf(seen[fps][k] - seen[240.0][k]) < 0.05 * absf(seen[240.0][k]) + 0.1, "%s at %d a second: %.2f, at 240: %.2f" % [["bank", "lean", "landing"][k], fps, seen[fps][k], seen[240.0][k]])
	ok(absf(seen[60.0][0]) > 15.0 and seen[60.0][2] > 8.0, "it does bank and it does give")
	_done(world)

## Banked thirty degrees away from a wall, the barrel and the eyes are still where the player aims, and the head is nearly upright.
func test_on_a_wall_it_looks_and_points_where_it_aims() -> void:
	var world := _world()
	var bodies := {}
	for wall: int in [1, -1]:
		for ads: float in [0.0, 1.0]:
			for aim: Vector2 in [Vector2(0, 0), Vector2(45, 0), Vector2(-45, 0), Vector2(90 * wall, 0), Vector2(45 * wall, 25)]:
				var av := Avatar.create(world, "wall%d" % bodies.size(), "veto", "attack")
				av.position = Vector3(bodies.size() * 3.0, 5, 0)
				var st := av.state
				st.weapon_id = "peregrine"
				st.velocity = Vector3(0, 0, -7)
				st.on_floor = false
				st.wall_run = wall
				st.ads = ads
				st.aim_yaw = deg_to_rad(aim.x)
				st.aim_pitch = deg_to_rad(aim.y)
				bodies[av] = "wall on the %s, aiming %d aside and %d up%s" % ["right" if wall > 0 else "left", aim.x, aim.y, " behind the sight" if ads > 0.0 else ""]
	await _pose(bodies.keys(), 70, true)
	var worst := [0.0, 0.0, 0.0]
	for av: Avatar in bodies:
		var aim := Basis.from_euler(Vector3(av.state.aim_pitch, av.state.aim_yaw, 0)) * Vector3.FORWARD
		var head := av._skeleton.global_basis.orthonormalized() * av._pose.gb[AvatarPose.HEAD]
		var barrel := rad_to_deg((-av._arms.gun.node.global_basis.z).angle_to(aim))
		var eyes := rad_to_deg(head.z.angle_to(aim))
		var tips := rad_to_deg(absf(asin(clampf(head.x.normalized().y, -1.0, 1.0))))
		ok(barrel < (1.5 if av.state.ads > 0.0 else 8.0), "%s: the barrel is %.1f degrees off" % [bodies[av], barrel])
		ok(eyes < 12.0, "%s: the eyes are %.1f degrees off" % [bodies[av], eyes])
		ok(tips < 24.0, "%s: the head hangs over by %.0f degrees" % [bodies[av], tips])
		worst = [maxf(worst[0], barrel), maxf(worst[1], eyes), maxf(worst[2], tips)]
	note("at worst the barrel is %.1f and the eyes %.1f degrees off the aim, the head %.0f from upright" % worst)
	_done(world)

## Behind a sight the butt of every rifle is in the shoulder, standing, crouched, walking, looking up and down, and the barrel stays on the aim.
func test_behind_a_sight_the_butt_is_in_the_shoulder() -> void:
	var world := _world()
	var bodies: Array = []
	for id: String in WeaponDB.WEAPONS:
		if AvatarHolds.of(id)["kind"] == &"rifle":
			var av := Avatar.create(world, id, "veto", "attack")
			av.position.x = bodies.size() * 3.0
			av.state.weapon_id = id
			av.state.ads = 1.0
			bodies.append(av)
	ok(bodies.size() >= 7, "%d rifles" % bodies.size())
	for how: Array in [["standing", 0.0, 0, 0.0], ["looking up", 0.6, 0, 0.0], ["looking down", -0.6, 0, 0.0], ["crouched", 0.0, 1, 0.0], ["walking", 0.0, 0, 2.4]]:
		for av: Avatar in bodies:
			av.state.aim_pitch = how[1]
			av.state.stance = how[2]
			av.state.velocity = Vector3(0, 0, -how[3])
		await _pose(bodies, 60)
		var far := 0.0
		for av: Avatar in bodies:
			var arms := av._arms
			var turn := Basis(arms.gun.mover.turn)
			var pocket := arms._flat.transposed() * (av._pose.rp[AvatarPose.UA_R] - arms._mid + av._pose.chest * AvatarHolds.POCKET)
			var off := (arms.gun.mover.at + turn * (arms.gun.butt - arms.gun.grip)).distance_to(pocket)
			ok(off < 0.12, "%s, %s: the butt is %.1f cm from the shoulder" % [av.state.weapon_id, how[0], off * 100.0])
			var aim := Basis(Vector3.RIGHT, av.state.aim_pitch) * Vector3.FORWARD
			ok(rad_to_deg((-turn.z).angle_to(aim)) < 1.0, "%s, %s: the barrel is %.1f degrees off" % [av.state.weapon_id, how[0], rad_to_deg((-turn.z).angle_to(aim))])
			far = maxf(far, off)
		note("%-12s the butt at most %.1f cm from the shoulder" % [how[0], far * 100.0])
	_done(world)

## In a boost the legs are drawn up under the body, both of them, as something that is lifted and does not run.
func test_a_boost_tucks_the_legs() -> void:
	var world := _world()
	var bodies: Array = []
	for skin: String in ["veto", "eclipse"]:
		for ahead: float in [0.0, 6.0]:
			var av := Avatar.create(world, skin + str(ahead), skin, "attack")
			av.position = Vector3(bodies.size() * 3.0, 6, 0)
			av.state.weapon_id = "merlin"
			av.state.on_floor = false
			av.state.velocity = Vector3(0, 3, -ahead)
			av.state.thrusting = true
			bodies.append(av)
	await _pose(bodies, 45)
	for av: Avatar in bodies:
		for side: Array in [["left", AvatarPose.UL_L, AvatarPose.FT_L], ["right", AvatarPose.UL_R, AvatarPose.FT_R]]:
			var leg: Vector3 = av._pose.rp[side[1]] - av._pose.rp[side[2]]
			between(leg.y, 0.40, 0.56, "%s: its %s foot under the hip, metres" % [av.combatant_id, side[0]])
	_done(world)

## A blade nobody wrote a row for is held as the other one is, not like a soldier's rifle.
func test_every_blade_is_held_like_a_blade() -> void:
	var blades := WeaponDB.WEAPONS.keys().filter(func(id: String) -> bool: return WeaponDB.WEAPONS[id]["slot"] == "melee")
	ok(blades.size() >= 2, "%d blades" % blades.size())
	for id: String in blades:
		eq(AvatarHolds.of(id)["kind"], &"knife", id + " is a blade")
		for hold: String in ["up", "ready", "run"]:
			eq(AvatarHolds.of(id)[hold], AvatarHolds.of("knife")[hold], "%s, %s: held as the knife is" % [id, hold])
	for id: String in WeaponDB.WEAPONS:
		ok(AvatarHolds.WEAPONS.has(id) or id in blades, id + " has a hold of its own")

## Out of a sprint with the weapon in one hand and straight behind the sight: the hand turns over in one move, it does not snap out of the arm's swing.
func test_a_one_handed_run_ends_without_a_snap() -> void:
	var world := _world()
	var bodies: Array = []
	for id: String in ["shrike", "estalo", "merlin", "acor"]:
		for later in 4:      # wherever the arm is in its swing
			var av := Avatar.create(world, "%s %d" % [id, later], "veto", "attack")
			av.position.x = bodies.size() * 3.0
			av.state.weapon_id = id
			av.state.velocity = Vector3(0, 0, -6.85)
			av.state.sprinting = true
			bodies.append(av)
	await _pose(bodies, 80)
	for i in 4:
		await _pose(bodies.filter(func(av: Avatar) -> bool: return int(av.combatant_id.right(1)) > i), 8)
	ok(bodies.all(func(av: Avatar) -> bool: return av._arms.one_hand), "all of them are carried in one hand")
	var was := {}
	var last := {}
	var worst := {}
	for i in range(-3, 30):
		if i >= 0:
			for av: Avatar in bodies:
				av.state.velocity = Vector3(0, 0, -4.0)
				av.state.sprinting = false
				av.state.ads = minf(1.0, i / 12.0)
		await _pose(bodies, 1)
		for av: Avatar in bodies:
			var id := av.state.weapon_id
			var now := (av._pose.gb[AvatarPose.HA_R] as Basis).get_rotation_quaternion()
			if last.has(av):
				var by: Quaternion = now * (last[av] as Quaternion).inverse()
				var spin := by.get_axis() * wrapf(by.get_angle(), -PI, PI) / DT if by.get_angle() > 0.0001 else Vector3.ZERO
				if was.has(av):
					worst[id] = maxf(worst.get(id, 0.0), rad_to_deg(spin.distance_to(was[av])))
				was[av] = spin
			last[av] = now
	for id: String in worst:
		ok(worst[id] < 750.0, "%s: from one frame to the next the hand turns %.0f degrees a second faster" % [id, worst[id]])
	note("the hand's turning changes by at most %s degrees a second from one frame to the next" % str(worst))
	_done(world)

# ------------------------------------------------------------------ helpers

func _world() -> Node3D:
	OS.low_processor_usage_mode_sleep_usec = 1      # (without a screen every frame would sleep)
	Avatar.movie_dt = DT                             # bodies go by frames here, so nothing depends on how busy the computer is
	var world := Node3D.new()
	tree.root.add_child(world)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(400, 1, 400)
	cs.position.y = -0.5
	ground.add_child(cs)
	world.add_child(ground)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 6)
	world.add_child(cam)
	cam.make_current()
	return world

func _done(world: Node3D) -> void:
	Avatar.movie_dt = -1.0
	world.queue_free()

class Drive extends Node:      # (bodies are moved where the game moves them: before the skeletons are posed, once a frame)
	var each: Callable
	func _process(_dt: float) -> void:
		each.call()

## Frames of a match for these bodies; `up`: as if they had just fired.
func _pose(bodies: Array, frames: int, up := false) -> void:
	var left := [frames]
	var drive := Drive.new()
	drive.each = func() -> void:
		if left[0] > 0:
			for av: Avatar in bodies:
				if up:
					av._since_fire = 0.0
				av.apply(av.state)
		left[0] -= 1
	tree.root.add_child(drive)
	while left[0] > 0:
		await tree.process_frame
	drive.free()

## The shader without its comments, and with what it includes.
static func _bare(code: String) -> String:
	return "\n".join(Array(code.split("\n")).map(func(line: String) -> String: return _bare((load(line.get_slice("\"", 1)) as ShaderInclude).code) if line.begins_with("#include") else line.get_slice("//", 0)))

## The number after `what` in the code: that of the `nth` time it is there.
static func _number(code: String, what: String, nth := 0) -> float:
	var at := -1
	for i in nth + 1:
		at = code.find(what, at + 1)
	return code.substr(at + what.length()).replace("=", " ").strip_edges().to_float() if at >= 0 else NAN

static func _lab(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	var f := func(x: float) -> float: return pow(x, 1.0 / 3.0) if x > 0.008856 else 7.787 * x + 16.0 / 116.0
	var x: float = f.call((0.4124 * l.r + 0.3576 * l.g + 0.1805 * l.b) / 0.95047)
	var y: float = f.call(0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b)
	var z: float = f.call((0.0193 * l.r + 0.1192 * l.g + 0.9505 * l.b) / 1.08883)
	return Vector3(116.0 * y - 16.0, 500.0 * (x - y), 200.0 * (y - z))
