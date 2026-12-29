class_name LineupSet
extends StageKit
## The terrace over the river at the end of the day, where the winners stand. x to the right, -z into the picture,
## metres; they stand around the origin. The parapet is z = EDGE; beyond it the town falls away to the river and the
## broken bridge. The sun is low behind their right shoulders, a work light on a tripod stands on their left.

const EDGE := -4.2
const HOUSE := -7.4                           # the front of the house at the left end of the terrace
const SUN := Vector3(0.207, 0.080, -0.975)    # toward it, as the sky shows it; its light falls a little steeper
const FLOOD := Vector3(-4.75, 2.05, -2.5)   # in the picture when the move starts, out of it at the end
const POOL := Vector4(0.2, 1.3, 3.6, 1.5)     # rain on the paving in front of them: middle x, z, half sizes
const FLOOR := Color("#8f887c")
# dark overhead, where the big word stands; what is left of the day lies low around the sun
const SKY := {
	"zenith_color": Color(0.05, 0.065, 0.09), "horizon_color": Color(0.15, 0.145, 0.15), "haze_color": Color(0.50, 0.31, 0.17),
	"ground_color": Color(0.07, 0.065, 0.06), "horizon_curve": 6.0, "haze_height": 0.045, "sun_dir": SUN, "sun_color": Color(0.34, 0.20, 0.10),
	"sun_disc": 0.0, "sun_glow": 6.0, "cloud_cover": 0.60, "cloud_soft": 0.22, "cloud_lit": Color(0.155, 0.16, 0.175),
	"cloud_dark": Color(0.045, 0.05, 0.06), "ridge_color": Color(0.05, 0.052, 0.055), "ridge_height": 0.045,
}

const AMBER := Color(1.0, 0.56, 0.24)

var env: Environment
var sky: ShaderMaterial

func build(root: Node3D) -> void:
	_terrace()
	_town()
	_bridge()
	_things(root)
	_growth()
	finish(root)
	puddle(root, POOL, "calcada_wave", 3.2, FLOOR, 0.8)
	_lights(root)
	_air(root)

## After a defeat the sun has gone: the same place, colder and darker.
func mood(won: bool) -> void:
	var sun: Array = lights["sun"][0]
	(sun[0] as Light3D).light_energy = float(sun[1]) * (1.0 if won else 0.3)
	sky.set_shader_parameter("sky_energy", 1.0 if won else 0.55)
	sky.set_shader_parameter("haze_color", SKY["haze_color"] if won else Color(0.33, 0.32, 0.32))
	(lights["rim"][0][0] as Light3D).light_color = AMBER if won else Color(0.66, 0.80, 1.0)

# ------------------------------------------------------------------ the terrace

func _terrace() -> void:
	walls.ground = 0.0
	walls.ledge = 50.0
	var granite := surf.skin("granite", Color.WHITE, 0.3, {"damp": 0.5})
	var slabs := surf.skin("granite_slab", Color.WHITE, 0.6, {"damp": 0.6})
	var brick := surf.skin("brick", Color.WHITE, 0.4)
	var tile := surf.skin("azulejo_star", Color("#2b4c7d"), 0.37, {"wear": 0.30, "under": "concrete", "damp": 0.5})
	walls.rect(1, 1, 0.0, HOUSE, 12.0, EDGE + 0.5, 10.0, surf.skin("calcada_wave", FLOOR, 0.4, {"damp": 0.6}))
	walls.rect(1, 1, 0.0, HOUSE, 12.0, EDGE - 0.4, EDGE + 0.5, slabs)
	# tiled panels between granite posts, a stone rail on top
	for i in 7:
		var x := -6.9 + i * 2.6
		var h := 0.52 if i == 5 else 1.12
		walls.box(Vector3(x - 0.21, 0, EDGE - 0.38), Vector3(x + 0.21, h, EDGE + 0.06), granite, "xXYZ")
		if i != 5:
			walls.box(Vector3(x - 0.27, h, EDGE - 0.43), Vector3(x + 0.27, h + 0.07, EDGE + 0.11), granite)
		if i == 4 or i == 6:
			continue
		var a := x + 0.21
		var b := x + 2.39
		walls.rect(2, 1, EDGE - 0.04, a, b, 0.16, 0.84, tile)
		walls.box(Vector3(a, 0, EDGE - 0.36), Vector3(b, 0.16, EDGE + 0.02), granite, "YZ")
		walls.box(Vector3(a, 0.84, EDGE - 0.40), Vector3(b, 0.96, EDGE + 0.05), granite, "yYZ")
	# one panel has come down
	for s: Array in [[3.71, 4.00, 0.84], [4.00, 4.21, 0.55], [4.21, 4.36, 0.24], [5.46, 5.64, 0.22], [5.64, 5.89, 0.47]]:
		walls.box(Vector3(s[0], 0, EDGE - 0.34), Vector3(s[1], s[2], EDGE - 0.04), brick, "xXYZ")
	walls.framed_box(Vector3(4.72, 0.24, EDGE + 0.50), Vector3(1.30, 0.12, 0.42), at(Vector3.ZERO, 24, 6, -14).basis, granite)
	for i in 14:
		var p := Vector3(4.85 + rng.randfn(0.0, 0.45), 0.07, EDGE + 0.15 + absf(rng.randfn(0.0, 0.40)))
		var size := Vector3(rng.randf_range(0.12, 0.36), rng.randf_range(0.10, 0.20), rng.randf_range(0.12, 0.28))
		walls.framed_box(p, size, at(Vector3.ZERO, rng.randf() * 360.0, rng.randf_range(-25, 25), rng.randf_range(-25, 25)).basis, brick if i % 3 else granite)

# ------------------------------------------------------------------ what lies beyond it

func _town() -> void:
	house(walls, at(Vector3(HOUSE + 1.75, 0, 9.4)), 1.75, -1.0, 0.0, 14.3, 0.0, 6.6, surf.skin("azulejo_diamond", Color("#2f63a8"), 0.42, {}))
	# roofs on the slope, only what stands higher than the rail
	outside.ground = -8.0
	outside.ledge = 20.0
	for h: Array in [[-11.2, -13.0, 2.0, 6.5, 6.0, 10.0, "#a2917a"], [-17.5, -19.0, 3.4, 8.0, 7.0, -14.0, "#b0685a"], [-8.4, -22.0, 1.5, 7.0, 6.0, 24.0, "#cbc4b2"],
			[-22.0, -31.0, 4.4, 9.0, 8.0, 6.0, "#c9a45c"]]:
		_gabled(h[0], h[1], h[2], h[3], h[4], h[5], surf.skin("plaster", Color(str(h[6])), rng.randf(), {}))
	# the church: its bells are gone, the sky shows through
	var t := at(Vector3(-15.4, 0, -37.0), 16)
	var pale := surf.skin("granite", Color.WHITE, 0.4)
	outside.framed_box(t * Vector3(0, -1.0, 0), Vector3(3.3, 10.0, 3.3), t.basis, pale, "xXZ")
	outside.framed_box(t * Vector3(0, 4.12, 0), Vector3(3.8, 0.28, 3.8), t.basis, pale)
	for x: float in [-1.2, 1.2]:
		for z: float in [-1.2, 1.2]:
			outside.framed_box(t * Vector3(x, 5.2, z), Vector3(0.75, 1.9, 0.75), t.basis, pale, "xXzZ")
	outside.framed_box(t * Vector3(0, 6.3, 0), Vector3(3.6, 0.35, 3.6), t.basis, pale)
	outside.column(t * Vector3(0, 6.45, 0), 1.5, 0.06, 1.5, 8, pale)

## A house seen over the rail: its walls from the eaves down, a tiled roof, a chimney.
func _gabled(x: float, z: float, eaves: float, wide: float, deep: float, yaw: float, skin: ArchSkin) -> void:
	var f := at(Vector3(x, eaves, z), yaw)
	var roof := surf.skin("rooftile", Color.WHITE, 0.5)
	outside.framed_box(f * Vector3(0, -4.0, 0), Vector3(wide, 8.0, deep), f.basis, skin, "xXZ")
	var w := wide * 0.5
	var d := deep * 0.5
	var top := deep * 0.28
	for s: float in [-1.0, 1.0]:
		outside.tri(f * Vector3(s * w, 0, s * d), f * Vector3(s * w, 0, -s * d), f * Vector3(s * w, top, 0), skin)
		outside.quad(f * Vector3(-s * (w + 0.25), -0.12, s * (d + 0.3)), f * Vector3(s * (w + 0.25), -0.12, s * (d + 0.3)), f * Vector3(s * (w + 0.25), top, 0), f * Vector3(-s * (w + 0.25), top, 0), roof)
	outside.framed_box(f * Vector3(w * 0.5, top, d * 0.2), Vector3(0.5, 1.0, 0.42), f.basis, surf.skin("brick", Color.WHITE, 0.5))
	for i in 3:
		outside.framed_box(f * Vector3((i - 1) * wide * 0.3, -1.3, d), Vector3(0.9, 1.4, 0.06), f.basis, surf.flat("void", Color(0.04, 0.045, 0.05)), "Z")

## The road bridge the river is known by. It comes from the right and goes away to the left; the second span is down.
func _bridge() -> void:
	var dark := surf.flat("void", Color(0.13, 0.135, 0.14))
	var d := Vector3(-0.6985, 0, -0.7156)
	var f := Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), Vector3(36, 0, -44))
	var span := 19.5
	for i in 7:
		outside.framed_box(f * Vector3(i * span, -5.5, 0), Vector3(2.4, 18.0, 6.0), f.basis, dark, "xXzZ")
		outside.framed_box(f * Vector3(i * span, 3.0, 0), Vector3(3.4, 0.9, 8.4), f.basis, dark)
	for s: Array in [[0.0, 24.0], [35.6, 117.0]]:
		var mid: float = (s[0] + s[1]) * 0.5
		var long: float = s[1] - s[0]
		outside.framed_box(f * Vector3(mid, 3.95, 0), Vector3(long, 1.0, 8.8), f.basis, dark)
		for z: float in [-4.3, 4.3]:
			outside.framed_box(f * Vector3(mid, 5.25, z), Vector3(long, 0.10, 0.10), f.basis, dark)
			for k in int(long / 2.6) + 1:
				outside.framed_box(f * Vector3(s[0] + k * 2.6, 4.85, z), Vector3(0.10, 0.85, 0.10), f.basis, dark, "xXzZ")
	# torn ends: broken slab, bent steel; the fallen span leans on its pier
	for i in 9:
		var z := -4.0 + i
		outside.framed_box(f * Vector3(24.0 + rng.randf_range(0.2, 1.3), 3.75 + rng.randf_range(-0.2, 0.2), z), Vector3(rng.randf_range(0.8, 2.6), 0.5, 1.0), f.basis, dark)
		outside.framed_box(f * Vector3(25.4, 3.3, z + 0.3), Vector3(2.8, 0.07, 0.07), f.basis * Basis(Vector3.BACK, rng.randf_range(-0.9, -0.1)), dark)
	outside.framed_box(f * Vector3(31.3, -1.6, 0), Vector3(12.4, 0.9, 8.6), f.basis * Basis(Vector3.BACK, 0.84), dark)
	for l: Array in [[4.0, 0.0], [44.0, 0.10], [63.0, 0.0], [82.0, -0.22], [101.0, 0.0]]:      # lamps along the road, some leaning
		var lean := f.basis * Basis(Vector3.BACK, float(l[1]))
		var foot := f * Vector3(l[0], 4.4, 4.0)
		outside.framed_box(foot + lean * Vector3(0, 2.6, 0), Vector3(0.16, 5.2, 0.16), lean, dark, "xXzZ")
		outside.framed_box(foot + lean * Vector3(0, 5.2, -0.9), Vector3(0.14, 0.12, 2.0), lean, dark)

# ------------------------------------------------------------------ what the squad has set up

func _things(root: Node3D) -> void:
	# the work light: two panels on a yoke, a tripod, its cable to the power case
	var head := Transform3D(Basis.looking_at(Vector3(0, 1.0, -0.5) - FLOOD), FLOOD)
	slab(gear, head, Vector3(0.68, 0.42, 0.07), 0.012, BLACK)
	for i in 7:
		gear.box(head * at(Vector3(-0.27 + i * 0.09, 0, 0.055)), Vector3(0.012, 0.36, 0.05), BLACK)
	for s: float in [-1.0, 1.0]:
		# a round reflector each: burning hot in the middle, falling off to a dark rim
		var mouth := head * at(Vector3(s * 0.165, 0, -0.037), 0, -90)
		var from := glow.verts.size()
		glow.lathe(mouth, PackedVector2Array([Vector2(0.150, 0), Vector2(0.138, 0.002), Vector2(0.105, 0.003), Vector2(0.066, 0.004), Vector2(0.030, 0.005)]), 24, WARM,
			PackedColorArray([WARM * 0.08, WARM * 0.25, WARM * 0.6, WARM, WARM]))
		for i in range(from, glow.verts.size()):
			glow.uv2s[i].y = 16.0 * pow(maxf(0.0, 1.0 - glow.verts[i].distance_to(mouth.origin) / 0.10), 2.0)
		steel.lathe(mouth, PackedVector2Array([Vector2(0.162, 0), Vector2(0.162, 0.016), Vector2(0.150, 0.016), Vector2(0.150, 0)]), 24, GREY, PackedColorArray(), false)
		gear.beam(head * Vector3(s * 0.36, 0.0, 0), head * Vector3(s * 0.36, -0.30, 0.02), 0.03, 0.012, DARK)
	gear.beam(head * Vector3(-0.36, -0.30, 0.02), head * Vector3(0.36, -0.30, 0.02), 0.012, 0.03, DARK)
	pipe([head * Vector3(0, -0.30, 0.02), Vector3(FLOOD.x, 1.55, FLOOD.z), Vector3(FLOOD.x, 0.35, FLOOD.z)], 0.018, DARK)
	for i in 3:
		var out := Vector3(cos(i * TAU / 3.0 + 0.4), 0, sin(i * TAU / 3.0 + 0.4))
		pipe([Vector3(FLOOD.x, 1.05, FLOOD.z), Vector3(FLOOD.x, 0.02, FLOOD.z) + out * 0.62], 0.013, DARK)
		pipe([Vector3(FLOOD.x, 0.42, FLOOD.z), Vector3(FLOOD.x, 0.48, FLOOD.z) + out * 0.34], 0.008, DARK)
	pipe([head * Vector3(0.1, -0.2, 0.06), Vector3(FLOOD.x - 0.05, 1.1, FLOOD.z - 0.08), Vector3(FLOOD.x + 0.02, 0.04, FLOOD.z - 0.2), Vector3(-3.9, 0.014, -3.0), Vector3(-3.25, 0.10, -3.2)], 0.009)
	hard_case(at(Vector3(-2.80, 0.20, -3.32), 9), Vector3(0.94, 0.39, 0.54), OLIVE, true)
	hard_case(at(Vector3(-2.86, 0.54, -3.34), -4), Vector3(0.68, 0.28, 0.42), DARK, true)
	prop(root, "crate", Vector3(-3.95, 0, -3.45), 78.0, 0.95)
	hard_case(at(Vector3(3.05, 0.24, EDGE + 0.62), -7), Vector3(1.05, 0.47, 0.58), DARK, true)
	hard_case(at(Vector3(2.92, 0.62, EDGE + 0.60), 3), Vector3(0.70, 0.28, 0.44), OLIVE, true)
	prop(root, "jerrycan", Vector3(3.86, 0, EDGE + 0.72), -18.0)
	# a dead street lamp, a dead wall lamp, and a small light of ours on the ground that shines up the house
	prop(root, "lamp_post", Vector3(-5.75, 0, EDGE + 0.45), 90.0)
	prop(root, "lamp_wall", Vector3(HOUSE + 0.40, 2.75, -0.9), 90.0)
	var up := Transform3D(Basis.looking_at(Vector3(-0.55, 1.0, -0.4)), Vector3(-6.45, 0.17, -2.2))
	slab(gear, up, Vector3(0.24, 0.17, 0.07), 0.01, BLACK)
	glow.box(up * at(Vector3(0, 0, -0.037)), Vector3(0.20, 0.13, 0.008), WARM * 2.6)

func _growth() -> void:
	for c: Array in [[-3.55, 0.94, -2.05, 0.82, 0.09, 46], [-3.25, 0.86, -3.05, 0.08, 0.17, 44], [-2.55, 0.84, -2.45, 0.30, 0.11, 24], [3.95, 0.96, 2.15, 0.84, 0.10, 56],
			[3.55, 0.86, 3.35, 0.05, 0.20, 50], [2.6, 0.84, 2.7, 0.40, 0.10, 20], [0.85, 1.12, 1.35, 0.50, 0.10, 26]]:      # x, y at the root, x, y at the tip, spread, leaves
		ivy(Vector3(c[0], c[1], EDGE + 0.06), Vector3(c[2], c[3], EDGE + 0.03), c[4], c[5], 0.27)
	ivy(Vector3(HOUSE + 0.05, 6.2, -4.4), Vector3(HOUSE + 0.05, 1.0, -3.7), 0.55, 210, 0.46, Vector3.RIGHT)
	ivy(Vector3(HOUSE + 0.05, 6.3, -4.4), Vector3(HOUSE + 0.05, 5.6, 0.6), 0.35, 90, 0.44, Vector3.RIGHT)
	for i in 10 if low else 22:
		tuft(Vector3(rng.randf_range(-6.8, 4.2), 0, EDGE + 0.12 + absf(rng.randfn(0.0, 0.18))), rng.randf_range(0.16, 0.40), DressGrowth.WEED if rng.randf() < 0.5 else DressGrowth.GRASS)
	for i in 18 if low else 46:
		litter(Vector3(rng.randf_range(-6.5, 5.0), 0, EDGE + 0.4 + pow(rng.randf(), 1.6) * 6.0), rng.randf_range(0.20, 0.46), [DressGrowth.LEAVES, DressGrowth.SCATTER, DressGrowth.LITTER][rng.randi() % 3])

# ------------------------------------------------------------------ light and air

func _lights(root: Node3D) -> void:
	var all := 1 | SET | STONE
	# the sun lies on the paving through the broken panel and draws their shadows toward the camera; on Low only the town has it
	var sun := DirectionalLight3D.new()
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 24.0
	_add(root, "sun", sun, Vector3(SUN.x, 0.20, SUN.z) * 20.0, Vector3.ZERO, AMBER, 2.4, OUTDOORS if low else SET | OUTDOORS, not low)
	sun.light_specular = 0.0       # or the water shows a white bar under it
	# its edge on the bodies is a light of its own without shadows: the coarse shadow body would eat the edge away
	_add(root, "rim", DirectionalLight3D.new(), Vector3(0.80, 0.42, -0.48) * 20.0, Vector3.ZERO, AMBER, 3.7, 1)
	# warm from the front on the left, steep enough that nobody stands in another's shadow
	_add(root, "key", _spot(24.0, 14.0, 0.8), Vector3(-2.3, 3.5, 5.2), Vector3(0.1, 1.05, -0.6), Color(1.0, 0.82, 0.62), 8.5, 1, not low)
	_add(root, "pool", _spot(30.0, 14.0, 1.0), Vector3(-2.3, 3.5, 5.2), Vector3(0.0, 0.3, -0.8), Color(1.0, 0.82, 0.62), 4.0, all, low)     # the same light once more, weaker, on them and the ground: on Low its shadow is the only one
	var flood := _spot(40.0, 9.0, 0.8)
	_add(root, "flood", flood, FLOOD + (Vector3(0, 1.0, -0.5) - FLOOD).normalized() * 0.12, Vector3(0, 1.0, -0.5), Color(1.0, 0.86, 0.66), 4.0, all)
	flood.light_volumetric_fog_energy = 1.4
	# cool and weak from the right
	_add(root, "fill", DirectionalLight3D.new(), Vector3(4.0, 2.0, 6.0), Vector3.ZERO, Color(0.52, 0.68, 0.90), 0.30, all | OUTDOORS)
	for g: String in ["fill", "pool", "flood"]:      # no hard reflections: the wet rim of the puddle would sparkle white
		(lights[g][0][0] as Light3D).light_specular = 0.0
	_add(root, "wall", _spot(50.0, 6.5, 0.9), Vector3(-6.5, 0.25, -2.25), Vector3(HOUSE, 2.0, -2.9), Color(1.0, 0.64, 0.32), 2.4, SET | STONE)
	# the parapet stands between the sun and the paving, but for the panel that has come down
	var w := DressMesh.new()
	w.box_mm(Vector3(HOUSE, 0, EDGE - 0.3), Vector3(4.0, 0.95, EDGE - 0.05), Color.WHITE)
	w.box_mm(Vector3(5.8, 0, EDGE - 0.3), Vector3(12.0, 0.95, EDGE - 0.05), Color.WHITE)
	mesh(root, "WallShade", w, StandardMaterial3D.new()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func _air(root: Node3D) -> void:
	sky = ShaderMaterial.new()
	sky.shader = load("res://shaders/atmo/sky.gdshader")
	for k: String in SKY:
		sky.set_shader_parameter(k, SKY[k])
	var n := FastNoiseLite.new()
	n.seed = 4042
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.008
	n.fractal_octaves = 5
	var img := n.get_seamless_image(512, 512, false, false, 0.2, true)
	img.generate_mipmaps()
	sky.set_shader_parameter("cloud_noise", ImageTexture.create_from_image(img))
	env = air(root, sky)
	env.background_mode = Environment.BG_SKY
	env.ambient_light_color = Color(0.50, 0.58, 0.72)
	env.ambient_light_energy = 0.14
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 12.0
	env.fog_depth_end = 190.0
	env.fog_depth_curve = 0.8
	env.fog_density = 0.85
	env.fog_light_color = Color(0.16, 0.125, 0.105)
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.0
	env.volumetric_fog_density = 0.010
	env.volumetric_fog_albedo = Color(1.0, 0.93, 0.85)
	env.volumetric_fog_length = 26.0
	dust(root, Vector3(-0.8, 1.4, -0.8), Vector3(4.2, 1.3, 2.4), 130)
	gulls(root, Vector3(9.0, 4.0, -62.0), [Color(15, 5.0, 0.0, 0.16), Color(17, 7.0, 0.12, 0.15), Color(13, 6.0, 0.55, 0.18), Color(20, 9.0, 0.7, 0.13)])
