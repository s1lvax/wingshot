class_name PostSet
extends StageKit
## The command post: a corner of the old market hall, its arch open on a stepped lane of the town, with a field post
## set up in it. x to the right, -z into the picture, metres; the wall with the arch is z = -3.4.

const WEST := -5.4
const EAST := 5.5
const NORTH := -3.4
const THICK := 0.55
const TOP := 4.2
const ARCH_X := 2.45
const ARCH_R := 1.25
const RING := 0.30
const SPRING := 2.1
const DADO := 1.12
const TABLE := Vector3(2.3, 0.0, -0.55)
const LAMP := Vector3(2.3, 2.3, -0.55)
const BAY := Vector3(4.66, 0.92, -1.7)      # middle of the turntable, on the bench top
const BENCH_FRONT := 4.0
const BENCH_BACK := 5.35
const BENCH_Z0 := -3.05
const BENCH_Z1 := -0.3
const FLOOR := Color("#a39c90")
const POOL := Vector4(0.45, 0.75, 1.15, 1.75)   # rain on the floor between the arch and the camera: middle x, z, half sizes
const LANE_YAW := -28.5                     # the lane runs away along the home view

# where a weapon lies in its two rests: [z, underside y, half width] in the model's own frame
const RESTS := {
	"shrike": [[-0.190, -0.001, 0.017], [-0.024, -0.043, 0.018]],
	"merlin": [[-0.354, 0.015, 0.029], [0.121, 0.053, 0.022]],
	"kestrel": [[-0.229, 0.017, 0.029], [0.247, -0.008, 0.025]],
	"harrier": [[-0.516, 0.013, 0.040], [0.109, 0.012, 0.020]],
	"peregrine": [[-0.423, 0.013, 0.029], [0.152, -0.011, 0.015]],
	"knife": [[-0.079, -0.024, 0.003], [0.031, -0.018, 0.010]],
}

var plate: Node3D                 # the turntable
var stand: Node3D                 # where the operator stands; their key and rim lights go with it
var env: Environment
var haze: ShaderMaterial
var sky: ShaderMaterial          # what metal mirrors: `bench` 0..1 adds the soft light behind the camera of the bay
var _paint: StandardMaterial3D

func build(root: Node3D) -> void:
	_paint = paint_mat(0.55, 0.2)
	_room()
	_lane()
	_screens()
	_table(root)
	_lamp()
	_bench(root)
	_things(root)
	_growth()
	finish(root, plan("ribeira", 512 if low else 1024))
	puddle(root, POOL, "tilefloor", 1.6, FLOOR)
	_haze(root)
	_lights(root)
	_air(root)

# ------------------------------------------------------------------ the hall

func _ring(a: float, r: float, z: float) -> Vector3:
	return Vector3(ARCH_X + cos(a) * r, SPRING + sin(a) * r, z)

func _room() -> void:
	walls.ground = 0.0
	walls.ledge = TOP
	var plaster := surf.skin("plaster", Color("#8f8a7c"), 0.31, {"wear": 0.42, "under": "brick", "dry": 0.65, "damp": 0.4})
	var tile := surf.skin("azulejo_facet", Color("#2b4c7d"), 0.44, {"wear": 0.28, "under": "concrete", "dry": 0.6, "damp": 0.3})
	var granite := surf.skin("granite", Color.WHITE, 0.52, {"damp": 0.5, "dry": 0.35})
	var l := ARCH_X - ARCH_R - RING
	var r := ARCH_X + ARCH_R + RING
	for s: Array in [[WEST, l], [r, EAST]]:
		walls.rect(2, 1, NORTH, s[0], s[1], 0.0, DADO, tile)
		walls.rect(2, 1, NORTH, s[0], s[1], DADO, TOP, plaster)
		walls.box(Vector3(s[0], DADO, NORTH), Vector3(s[1], DADO + 0.07, NORTH + 0.035), granite, "YyZ")
		walls.box(Vector3(s[0], 0, NORTH), Vector3(s[1], 0.14, NORTH + 0.03), granite, "YZ")
	var n := walls.pieces(18)
	for i in n:
		var pa := _ring(PI * i / n, ARCH_R + RING, NORTH)
		var pb := _ring(PI * (i + 1) / n, ARCH_R + RING, NORTH)
		walls.quad(pb, pa, Vector3(pa.x, TOP, NORTH), Vector3(pb.x, TOP, NORTH), plaster)
	# the arch: thirteen stones, every other one longer; quoins down the jambs
	for k in 13:
		var a := PI * k / 13.0 + 0.007
		var b := PI * (k + 1) / 13.0 - 0.007
		var ro := ARCH_R + RING + (0.08 if k % 2 == 0 else 0.0)
		var f := NORTH + 0.05 + rng.randf() * 0.025
		var w := NORTH - THICK - 0.04
		walls.quad(_ring(b, ARCH_R, f), _ring(a, ARCH_R, f), _ring(a, ro, f), _ring(b, ro, f), granite)
		walls.quad(_ring(b, ARCH_R, w), _ring(a, ARCH_R, w), _ring(a, ARCH_R, f), _ring(b, ARCH_R, f), granite)
		walls.quad(_ring(b, ro, f), _ring(a, ro, f), _ring(a, ro, NORTH), _ring(b, ro, NORTH), granite)
		walls.quad(_ring(a, ARCH_R, f), _ring(a, ARCH_R, NORTH), _ring(a, ro, NORTH), _ring(a, ro, f), granite)
		walls.quad(_ring(b, ARCH_R, NORTH), _ring(b, ARCH_R, f), _ring(b, ro, f), _ring(b, ro, NORTH), granite)
	for k in 5:
		for side: float in [-1.0, 1.0]:
			var x0 := ARCH_X + side * ARCH_R
			var x1 := x0 + side * (RING + (0.11 if k % 2 == 0 else 0.0))
			walls.box(Vector3(minf(x0, x1), k * 0.42 + 0.005, NORTH - THICK - 0.04), Vector3(maxf(x0, x1), k * 0.42 + 0.414, NORTH + 0.05 + rng.randf() * 0.025), granite, "xXYyZ")
	walls.rect(0, -1, EAST, NORTH, 3.6, 0.0, TOP, plaster)
	walls.rect(1, 1, 0.0, WEST, EAST, NORTH, 4.6, surf.skin("tilefloor", FLOOR, 0.3, {"wear": 0.24, "under": "concrete", "damp": 0.5, "dry": 0.1}))
	walls.rect(1, 1, 0.012, ARCH_X - ARCH_R, ARCH_X + ARCH_R, NORTH - THICK - 0.1, NORTH + 0.02, surf.skin("granite_slab", Color.WHITE, 0.6, {"dry": 0.0}))

# ------------------------------------------------------------------ the lane outside

const LANE := 1.75    # half its width

func _lane() -> void:
	var f := at(Vector3(ARCH_X, 0, NORTH - THICK), LANE_YAW)
	var stone := surf.skin("cobble", Color.WHITE, 0.2, {"damp": 0.7})
	var edge := surf.skin("granite_slab", Color.WHITE, 0.7, {"damp": 0.6})
	outside.ground = 0.0
	outside.ledge = 50.0
	outside.framed_box(f * Vector3(0, -0.12, -2.0), Vector3(7.0, 0.2, 4.4), f.basis, stone, "Y")
	for i in 24:       # the steps climb away from the arch
		var y := 0.165 * (i + 1)
		outside.ground = y
		outside.framed_box(f * Vector3(0, y - 0.12, -4.2 - i * 0.82 - 0.45), Vector3(LANE * 2.0, 0.24, 0.9), f.basis, edge if i % 4 == 0 else stone, "YZ")
	var houses := [[-1.0, 1.6, 6.8, 0.0, 6.6, "#c08f4a", "plaster"], [-1.0, 6.8, 12.0, 0.9, 7.6, "#2f63a8", "azulejo_star"], [-1.0, 12.0, 19.5, 2.0, 6.6, "#b0685a", "plaster"],
		[1.0, 1.2, 6.0, 0.0, 7.4, "#cbc4b2", "plaster"], [1.0, 6.0, 11.6, 0.8, 6.2, "#3f7f6a", "azulejo_diamond"], [1.0, 11.6, 19.5, 1.9, 8.8, "#c9a45c", "plaster"]]
	for h: Array in houses:
		house(outside, f, LANE, h[0], h[1], h[2], h[3], h[4], surf.skin(h[6], Color(str(h[5])), rng.randf(), {}))
	# a church tower at the head of the steps: only its shape is left in the mist
	var pale := surf.skin("granite", Color.WHITE, 0.4)
	outside.framed_box(f * Vector3(0.75, 8.5, -25.0), Vector3(2.7, 11.0, 2.7), f.basis, pale, "xXZ")
	outside.framed_box(f * Vector3(0.75, 14.15, -25.0), Vector3(3.1, 0.35, 3.1), f.basis, pale, "xXZy")
	outside.framed_box(f * Vector3(0.75, 15.5, -25.0), Vector3(1.9, 2.4, 1.9), f.basis, pale, "xXZ")
	outside.column(f * Vector3(0.75, 16.7, -25.0), 1.0, 0.1, 1.8, 8, pale)

# ------------------------------------------------------------------ the equipment

func _screens() -> void:
	var mid := Vector3(0.44, 0, -3.12)
	for x: float in [-0.46, 0.46]:
		for z: float in [-0.2, 0.2]:
			slab(gear, at(mid + Vector3(x, 1.02, z)), Vector3(0.036, 2.04, 0.036), 0.005, DARK)
	for y: float in [0.05, 0.80, 1.30, 2.02]:
		slab(gear, at(mid + Vector3(0, y, 0)), Vector3(0.94, 0.028, 0.43), 0.006, DARK)
	for i in 3:
		rack_unit(at(mid + Vector3(0, 0.18 + i * 0.205, -0.01)), 0.86, 0.18, [9, 15, 6][i])
	monitor(at(mid + Vector3(-0.23, 0.985, 0.13), -9, -4), 0.40, 0.25, 0.25)
	monitor(at(mid + Vector3(0.23, 0.985, 0.13), -17, -4), 0.40, 0.25, 0.5)
	monitor(at(mid + Vector3(0.0, 1.62, 0.17), -14, -3), 0.92, 0.535, 0.0)
	# a relay on top, two whips, cables down the back
	slab(gear, at(mid + Vector3(0.14, 2.11, 0), 8), Vector3(0.42, 0.15, 0.28), 0.012, OLIVE)
	for x: float in [0.0, 0.28]:
		pipe([mid + Vector3(x, 2.18, -0.04), mid + Vector3(x + 0.03, 2.9, -0.05)], 0.004, BLACK)
	for i in 4:
		light(mid + Vector3(0.02 + i * 0.03, 2.13, 0.147), 0.008, HOT * 1.3, 0.2 * i)
	for i in 4:
		var x := 0.80 + i * 0.03
		pipe([Vector3(x - 0.2, 1.5 - i * 0.1, -3.30), Vector3(x + 0.10, 0.9, -3.31), Vector3(x + 0.06, 0.2, -3.28), Vector3(x + 0.12, 0.02, -3.1 + i * 0.05), Vector3(x + 0.8, 0.018, -2.2 + i * 0.07), Vector3(1.75 + i * 0.03, 0.018, -1.2), Vector3(1.8 + i * 0.03, 0.03, -0.75)], 0.011 - i * 0.0015)
	# a cable tray under the ceiling
	slab(gear, at(Vector3(-1.2, 3.12, NORTH + 0.10)), Vector3(8.0, 0.05, 0.16), 0.008, DARK)
	for i in 4:
		cable(Vector3(-4.9, 3.17 + (i % 2) * 0.02, NORTH + 0.05 + i * 0.03), Vector3(0.8, 3.17, NORTH + 0.05 + i * 0.03), 0.01, 0.012)

func _table(root: Node3D) -> void:
	var top := at(TABLE + Vector3(0, 0.92, 0), 0, 15)
	slab(gear, top, Vector3(1.86, 0.07, 1.16), 0.012, BLACK)
	var y := 0.0365
	screens.quad(top * Vector3(-0.83, y, 0.483), top * Vector3(0.83, y, 0.483), top * Vector3(0.83, y, -0.483), top * Vector3(-0.83, y, -0.483), Color(0.75, 0, 0))
	for s: float in [-1.0, 1.0]:
		slab(gear, top * at(Vector3(s * 0.90, 0.045, 0)), Vector3(0.07, 0.05, 1.18), 0.01, DARK)
		slab(gear, top * at(Vector3(0, 0.045, s * 0.555)), Vector3(1.86, 0.05, 0.06), 0.01, DARK)
		for e: float in [-1.0, 1.0]:
			slab(steel, top * at(Vector3(s * 0.90, 0.05, e * 0.555)), Vector3(0.10, 0.062, 0.10), 0.012, GREY)
	strip(top * Vector3(-0.86, -0.012, 0.588), top * Vector3(0.86, -0.012, 0.588), 0.007, HOT * 1.3)
	# a flat shelf behind the screen, trestles, a case of electronics between them
	slab(gear, at(TABLE + Vector3(0, 1.075, -0.70)), Vector3(1.86, 0.035, 0.30), 0.008, DARK)
	for s: float in [-0.72, 0.72]:
		var p := TABLE + Vector3(s, 0, 0)
		gear.beam(p + Vector3(0, 0.80, 0.45), p + Vector3(0, 0, 0.62), 0.05, 0.05, DARK)
		gear.beam(p + Vector3(0, 1.06, -0.72), p + Vector3(0, 0, -0.80), 0.05, 0.05, DARK)
		gear.beam(p + Vector3(0, 0.22, 0.58), p + Vector3(0, 0.22, -0.78), 0.04, 0.04, DARK)
		gear.beam(p + Vector3(0, 0.80, 0.40), p + Vector3(0, 1.04, -0.60), 0.05, 0.06, DARK)
	gear.beam(TABLE + Vector3(-0.72, 0.24, -0.1), TABLE + Vector3(0.72, 0.24, -0.1), 0.05, 0.05, DARK)
	rack_unit(at(TABLE + Vector3(0.05, 0.40, -0.12)), 1.02, 0.24, 18)
	hard_case(at(TABLE + Vector3(-0.02, 0.145, 0.22), 2), Vector3(0.92, 0.26, 0.40), OLIVE)
	# on the shelf: a field radio, a tin mug, a handset on its cord
	prop(root, "radio", TABLE + Vector3(0.62, 1.093, -0.70), -24.0, 1.15)
	steel.lathe(at(TABLE + Vector3(-0.30, 1.093, -0.70)), PackedVector2Array([Vector2(0.036, 0), Vector2(0.038, 0.004), Vector2(0.038, 0.085), Vector2(0.034, 0.085), Vector2(0.033, 0.02)]), 14, BONE * 0.8)
	slab(gear, at(TABLE + Vector3(0.12, 1.125, -0.70), 24), Vector3(0.30, 0.065, 0.21), 0.01, OLIVE)
	light(TABLE + Vector3(0.20, 1.135, -0.585), 0.009, HOT * 1.3, 0.7)

func _lamp() -> void:
	# an enamel shade off a quay, hung from its own flex
	gear.lathe(at(LAMP), PackedVector2Array([Vector2(0.250, 0), Vector2(0.250, 0.018), Vector2(0.236, 0.03), Vector2(0.19, 0.085), Vector2(0.11, 0.15), Vector2(0.058, 0.18), Vector2(0.055, 0.29), Vector2(0.03, 0.31)]), 14 if low else 26, Color(0.17, 0.22, 0.20))
	glow.cyl(at(LAMP + Vector3(0, 0.004, 0)), 0.236, 0.05, 0.15, 18, WARM * 1.5, false)
	glow.lathe(at(LAMP + Vector3(0, -0.015, 0)), PackedVector2Array([Vector2(0.004, 0), Vector2(0.032, 0.012), Vector2(0.042, 0.04), Vector2(0.036, 0.07), Vector2(0.02, 0.12)]), 12, WARM * 16.0)
	pipe([LAMP + Vector3(0, 0.30, 0), LAMP + Vector3(0.01, 1.2, 0), LAMP + Vector3(0.0, 2.4, 0)], 0.007)

## The equipment bay along the east wall: a black bench, a black panel behind it, two thin lights, a turntable.
func _bench(root: Node3D) -> void:
	var y := BAY.y
	var z0 := BENCH_Z0
	var z1 := BENCH_Z1
	var mid := (z0 + z1) * 0.5
	var long := z1 - z0
	var rows := [[BENCH_FRONT, 0.0], [4.85, 0.04], [5.12, 0.25], [5.27, 0.6], [BENCH_BACK, 1.0]]
	for i in rows.size() - 1:
		_plate_quad(Vector3(rows[i][0], y, z0), Vector3(rows[i][0], y, z1), Vector3(rows[i + 1][0], y, z1), Vector3(rows[i + 1][0], y, z0), rows[i][1], rows[i + 1][1], rows[i][0])
	rows = [[y, 1.0], [y + 0.07, 0.55], [y + 0.2, 0.24], [1.38, 0.05], [1.62, 0.2], [1.74, 0.6], [1.80, 1.0]]
	for i in rows.size() - 1:
		_plate_quad(Vector3(BENCH_BACK, rows[i][0], z0), Vector3(BENCH_BACK, rows[i][0], z1), Vector3(BENCH_BACK, rows[i + 1][0], z1), Vector3(BENCH_BACK, rows[i + 1][0], z0), rows[i][1], rows[i + 1][1], rows[i][0])
	_plate_quad(Vector3(BENCH_FRONT + 0.03, 0.0, z0), Vector3(BENCH_FRONT + 0.03, 0.0, z1), Vector3(BENCH_FRONT + 0.03, y - 0.05, z1), Vector3(BENCH_FRONT + 0.03, y - 0.05, z0), 0.0, 0.0, 0.0)
	strip(Vector3(BENCH_BACK - 0.012, y + 0.010, z0 + 0.05), Vector3(BENCH_BACK - 0.012, y + 0.010, z1 - 0.05), 0.007, HOT * 1.3)
	strip(Vector3(BENCH_BACK - 0.012, 1.795, z0 + 0.05), Vector3(BENCH_BACK - 0.012, 1.795, z1 - 0.05), 0.007, HOT * 1.3)
	slab(gear, at(Vector3(BENCH_FRONT + 0.02, y - 0.026, mid)), Vector3(0.05, 0.05, long), 0.008, DARK)
	slab(gear, at(Vector3(5.16, 1.84, mid)), Vector3(0.46, 0.07, long), 0.012, BLACK)
	slab(gear, at(Vector3(5.42, 0.92, mid)), Vector3(0.10, 1.84, long + 0.04), 0.01, BLACK)
	for z: float in [z0, z1]:
		slab(gear, at(Vector3(5.16, 1.36, z)), Vector3(0.44, 0.92, 0.035), 0.008, BLACK)
		slab(gear, at(Vector3(4.68, 0.45, z)), Vector3(1.32, 0.90, 0.035), 0.008, BLACK)
	for i in 3:
		light(Vector3(4.925, 1.835, z1 - 0.18 - i * 0.03), 0.007, HOT * 1.3, 0.0 if i > 0 else 0.6)
	# the turntable: two rings with a hairline of light between them
	plate = Node3D.new()
	plate.name = "Plate"
	plate.position = BAY
	root.add_child(plate)
	var disc := DressMesh.new()
	var rim := DressMesh.new()
	var n := 32 if low else 64
	for i in n:
		var a := Vector2.from_angle(TAU * i / n) * 0.42
		var b := Vector2.from_angle(TAU * (i + 1) / n) * 0.42
		disc.tri_facing(Vector3(0, 0.022, 0), Vector3(a.x, 0.022, a.y), Vector3(b.x, 0.022, b.y), Color(1, 0, 0), Vector3.UP)
	for i in disc.verts.size():
		disc.uvs[i] = Vector2(disc.verts[i].x, disc.verts[i].z)
	rim.lathe(Transform3D.IDENTITY, PackedVector2Array([Vector2(0.43, 0), Vector2(0.43, 0.012), Vector2(0.42, 0.022)]), n, GREY * 0.8, PackedColorArray(), false)
	mesh(plate, "Disc", disc, shader_mat("bay"))
	mesh(plate, "Rim", rim, _paint)
	glow.lathe(at(BAY), PackedVector2Array([Vector2(0.436, 0.001), Vector2(0.432, 0.003)]), n, HOT * 0.8, PackedColorArray(), false)

func _plate_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, near: float, far: float, v0: float) -> void:
	var from := bay.verts.size()
	bay.quad(a, b, c, d, Color(0, near, 0), Rect2(a.z, v0 + a.distance_to(d), b.z - a.z, -a.distance_to(d)))
	for i in range(from, bay.verts.size()):
		if (bay.verts[i] - a).dot(d - a) > 0.0001:
			bay.cols[i] = Color(0, far, 0)

## Two thin posts with a fork each, under the places where the weapon can rest. In the weapon's frame.
func cradle(id: String, lift: float) -> MeshInstance3D:
	if not RESTS.has(id):
		return null
	var m := DressMesh.new()
	var k := 0.45 if id in ["shrike", "knife"] else 1.0
	for r: Array in RESTS[id]:
		var z: float = r[0]
		var top: float = r[1]
		var w: float = r[2] + 0.002
		m.cyl(Transform3D(Basis.IDENTITY, Vector3(0, -lift + 0.022, z)), 0.017 * k, 0.014 * k, 0.006 * k, 16, GREY)
		m.cyl(Transform3D(Basis.IDENTITY, Vector3(0, -lift + 0.022, z)), 0.0042 * k, 0.0042 * k, lift - 0.022 + top - 0.008 * k, 12, GREY)
		m.box(Transform3D(Basis.IDENTITY, Vector3(0, top - 0.004 * k, z)), Vector3(w * 2.0 + 0.004, 0.006 * k, 0.010 * k), GREY)
		for s: float in [-1.0, 1.0]:
			m.box(Transform3D(Basis.IDENTITY, Vector3(s * w, top + 0.006 * k, z)), Vector3(0.0025 * k, 0.022 * k, 0.010 * k), GREY)
	var mi := MeshInstance3D.new()
	mi.name = "Cradle"
	mi.mesh = m.commit()
	mi.material_override = paint_mat(0.4, 0.9)
	return mi

func _things(root: Node3D) -> void:
	# the arch is closed knee-high; two rifles stand in a rack of four
	prop(root, "sandbags", Vector3(ARCH_X, 0.0, NORTH - 0.20), 90.0, 0.87, STONE)
	var rack := Vector3(4.62, 0, NORTH)
	slab(gear, at(rack + Vector3(0, 1.62, 0.03)), Vector3(0.98, 1.50, 0.04), 0.008, BLACK)
	for h: float in [1.12, 1.92]:
		slab(gear, at(rack + Vector3(0, h, 0.09)), Vector3(0.96, 0.05, 0.10), 0.008, DARK)
	strip(rack + Vector3(-0.44, 2.40, 0.06), rack + Vector3(0.44, 2.40, 0.06), 0.008, HOT * 1.3)
	var i := 0
	for g: String in ["harrier", "peregrine"]:
		var ps := load("res://assets/models/weapons/%s_carbon_far.glb" % g) as PackedScene
		if ps != null:
			var w := ps.instantiate() as Node3D
			# muzzle up, right side to the room
			w.transform = Transform3D(Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, -1, 0)), rack + Vector3(-0.36 + i * 0.24, 1.36, 0.13))
			for mi: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
				mi.layers = SET
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(w)
		i += 1
	# along the wall behind the operator: transport cases on the left, fuel on the right
	hard_case(at(Vector3(-2.86, 0.19, -3.04), 3), Vector3(0.90, 0.37, 0.52), OLIVE, true)
	hard_case(at(Vector3(-2.80, 0.52, -3.06), -5), Vector3(0.66, 0.28, 0.42), DARK, true)
	hard_case(at(Vector3(-3.95, 0.24, -3.00), -8), Vector3(0.80, 0.47, 0.60), DARK, true)
	prop(root, "drum_b", Vector3(-0.55, 0, -3.02), 40.0)
	prop(root, "jerrycan", Vector3(-1.05, 0, -3.12), 24.0)
	prop(root, "crate", Vector3(3.62, 0, -2.75), 12.0, 0.8)

func _growth() -> void:
	ivy(Vector3(0.98, 4.0, NORTH + 0.07), Vector3(1.00, 1.2, NORTH + 0.07), 0.16, 60, 0.34)
	ivy(Vector3(1.2, 3.75, NORTH + 0.05), Vector3(-0.5, 3.45, NORTH + 0.05), 0.20, 46, 0.36)
	ivy(Vector3(3.6, 3.9, NORTH + 0.05), Vector3(4.15, 2.2, NORTH + 0.07), 0.18, 40, 0.34)
	for i in 10 if low else 22:
		var x := rng.randf_range(-0.94, 0.94)
		var y := SPRING + sqrt(1.0 - x * x) * ARCH_R
		strand(Vector3(ARCH_X + x * ARCH_R, y + 0.05, NORTH - rng.randf_range(0.1, 0.5)), rng.randf_range(0.16, 0.30), rng.randf_range(0.25, 0.75) * (1.0 + 0.5 * absf(x)))
	for p: Vector3 in [Vector3(1.0, 0, -3.1), Vector3(1.32, 0, -2.92), Vector3(3.85, 0, -3.2), Vector3(-1.62, 0, -3.28), Vector3(3.2, 0, -3.0)]:
		tuft(p, rng.randf_range(0.22, 0.42), DressGrowth.WEED if rng.randf() < 0.5 else DressGrowth.GRASS)
	for i in 14 if low else 34:       # leaves the wind has brought in through the arch
		var t := rng.randf()
		litter(Vector3(ARCH_X - 0.3 + rng.randfn(0.0, 0.5 + t * 0.9), 0.0, NORTH + 0.2 + t * t * 4.2), rng.randf_range(0.22, 0.5), [DressGrowth.LEAVES, DressGrowth.SCATTER, DressGrowth.LITTER][rng.randi() % 3])

# ------------------------------------------------------------------ light and air

## The sky at the end of the lane and the mist standing in it, from the back to the front.
func _haze(root: Node3D) -> void:
	var f := at(Vector3(ARCH_X, 0, NORTH - THICK), LANE_YAW)
	# the sky is a solid sheet: water on the floor mirrors only what is solid
	var air := DressMesh.new()
	var low_light := Color(0.66, 0.70, 0.73)
	var high_light := Color(0.45, 0.52, 0.60)
	for r: Array in [[-3.0, 0.0, low_light, low_light], [0.0, 14.0, low_light, high_light], [14.0, 60.0, high_light, high_light]]:
		var from := air.verts.size()
		air.facing(f * Vector3(-40, r[0], -60), f * Vector3(40, r[0], -60), f * Vector3(40, r[1], -60), f * Vector3(-40, r[1], -60), r[2], f.basis.z)
		for i in range(from, air.verts.size()):
			if air.verts[i].y > float(r[1]) - 0.01:
				air.cols[i] = r[3]
	var plain := StandardMaterial3D.new()
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.vertex_color_use_as_albedo = true
	plain.vertex_color_is_srgb = true
	mesh(root, "Sky", air, plain, false, OUTDOORS)
	var m := DressMesh.new()
	for c: Array in [[30.0, 0.50], [18.0, 0.30], [11.0, 0.20], [6.5, 0.11], [3.4, 0.05]]:
		var z: float = c[0]
		var w := 4.0 + z * 0.5
		m.quad(f * Vector3(-w, -3, -z), f * Vector3(w, -3, -z), f * Vector3(w, 5.0 + z * 0.9, -z), f * Vector3(-w, 5.0 + z * 0.9, -z), Color(1, 1, 1, c[1]), Rect2(z * 0.13, 0, 1, 1))
	haze = shader_mat("haze", {"masks": ctx.tex(DressCtx.TEX + "decay_masks.png")})
	mesh(root, "Haze", m, haze, false, OUTDOORS)

func _lights(root: Node3D) -> void:
	var all := 1 | SET | STONE
	# grey morning through the arch, low, long on the floor
	var day := _spot(13.0, 26.0, 0.5)
	_add(root, "day", day, Vector3(4.4, 4.2, -12.0), Vector3(0.9, 0.9, 0.2), Color(0.80, 0.89, 1.0), 9.0, 1 | SET, true)
	day.light_volumetric_fog_energy = 1.1
	day.light_specular = 0.0       # or the water shows a white hole where it stands
	# the lamp over the table
	var lamp := _spot(34.0, 6.5, 0.7)
	_add(root, "lamp", lamp, LAMP + Vector3(0, 0.06, 0), LAMP + Vector3(-0.08, -1, -0.25), Color(1.0, 0.70, 0.40), 7.0, all, not low)
	lamp.light_volumetric_fog_energy = 1.6
	# on the operator, wherever they stand and as seen from the camera (+z): a warm key from the right, a cool edge from
	# behind on the left, a warm one on the right
	stand = Node3D.new()
	stand.name = "Stand"
	root.add_child(stand)
	_add(stand, "key", _spot(26.0, 9.0, 0.8), Vector3(1.95, 2.45, 1.75), Vector3(0, 1.15, 0), Color(1.0, 0.82, 0.62), 5.6, 1, true)
	_add(stand, "rim", _spot(34.0, 6.0), Vector3(-1.5, 2.5, -1.05), Vector3(0, 1.2, 0), Color(0.80, 0.90, 1.0), 8.0, 1)
	_add(stand, "rim", _spot(34.0, 6.0), Vector3(1.55, 1.9, -1.1), Vector3(0, 1.1, 0), Color(1.0, 0.70, 0.40), 2.6, 1)
	# the painted wall on the operators page, from above and behind them
	_add(root, "wash", _spot(42.0, 6.0, 0.9), Vector3(-0.85, 3.7, -2.35), Vector3(-1.40, 1.45, NORTH), Color(1.0, 0.82, 0.60), 2.8, SET)
	# what the screens and the strips give off
	_add(root, "glow", _glow(2.4), TABLE + Vector3(0, 1.35, 0.1), TABLE + Vector3(0, 1.35, 0.1), Color(1.0, 0.50, 0.12), 0.40, all)
	_add(root, "glow", _glow(2.2), Vector3(0.35, 1.45, -2.45), Vector3(0.35, 1.45, -2.45), Color(1.0, 0.50, 0.12), 0.45, all)
	# cool and weak from the camera's side, nearly level so that it passes over the floor: nothing falls to plain black
	_add(root, "fill", DirectionalLight3D.new(), Vector3(-1.6, 1.0, 6.0), Vector3(0.4, 0.2, 0.0), Color(0.56, 0.70, 0.86), 0.11, all)
	for g: String in ["glow", "fill"]:
		for e: Array in lights[g]:
			(e[0] as Light3D).light_specular = 0.0
	_add(root, "glow", _spot(38.0, 2.6), Vector3(4.15, 2.75, -2.25), Vector3(4.42, 1.65, NORTH), Color(1.0, 0.74, 0.46), 2.6, all)     # over the weapon rack
	# the bay. On the weapon: a broad soft light from over the camera's shoulder, a long thin one above, a cool edge
	# from behind on the left, amber from the strip. On the bench only a weak pool with the weapon's shadow in it.
	_add(root, "bay", _area(Vector2(1.5, 0.5), 4.0), Vector3(3.0, 2.25, BAY.z - 0.45), BAY + Vector3(0, 0.3, 0), Color(1.0, 0.92, 0.80), 1.7, 1)
	_add(root, "bay", _area(Vector2(1.8, 0.10), 2.4), Vector3(4.60, 2.05, BAY.z), BAY + Vector3(0.04, 0.25, 0), Color(1.0, 0.94, 0.86), 4.8, 1)
	_add(root, "bay", _spot(34.0, 4.0), Vector3(5.15, 1.70, BENCH_Z0 + 0.1), BAY + Vector3(0, 0.3, 0), Color(0.66, 0.82, 1.0), 5.0, 1)
	_add(root, "bay", _spot(34.0, 4.0), Vector3(5.25, 1.05, BENCH_Z1 - 0.1), BAY + Vector3(0, 0.3, 0), Color(1.0, 0.52, 0.14), 0.9, 1)
	_add(root, "bay", _spot(30.0, 4.0), Vector3(3.35, 1.95, -0.15), BAY + Vector3(0, 0.3, 0), Color(1.0, 0.95, 0.88), 1.6, 1)      # so that a turned weapon still shows its own colours
	_add(root, "bay", _spot(24.0, 4.0, 1.2), Vector3(4.40, 2.95, BAY.z - 0.05), BAY, Color(1.0, 0.88, 0.72), 2.6, 1 | SET, not low)      # on the weapon too: a light draws its shadow anew only for what it lights
	((lights["bay"] as Array)[5][0] as Light3D).light_size = 0.10
	# outdoors
	_add(root, "outdoors", DirectionalLight3D.new(), Vector3(0, 9, -10), Vector3(1.5, 0, -14.0), Color(0.80, 0.88, 1.0), 0.75, OUTDOORS)
	# the walls stand between the morning and the room
	var w := DressMesh.new()
	var z := NORTH - THICK * 0.5
	var bars := [[WEST, ARCH_X - ARCH_R, 0.0, TOP + 1.0], [ARCH_X + ARCH_R, EAST, 0.0, TOP + 1.0], [ARCH_X - ARCH_R, ARCH_X + ARCH_R, SPRING + ARCH_R, TOP + 1.0]]
	for i in 6:
		var a := PI * 0.5 * i / 6.0
		var b := PI * 0.5 * (i + 1) / 6.0
		for s: float in [-1.0, 1.0]:
			var xa := ARCH_X + s * ARCH_R * cos(a)
			var xb := ARCH_X + s * ARCH_R * cos(b)
			bars.append([minf(xa, xb), maxf(xa, xb), SPRING + ARCH_R * (sin(a) + sin(b)) * 0.5, SPRING + ARCH_R + 0.05])
	for b: Array in bars:
		w.box_mm(Vector3(b[0], b[2], z - 0.2), Vector3(b[1], b[3], z + 0.2), Color.WHITE)
	var mi := mesh(root, "WallShade", w, StandardMaterial3D.new())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func _air(root: Node3D) -> void:
	sky = shader_mat("room_sky")
	env = air(root, sky)
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.013, 0.015)
	env.ambient_light_color = Color(0.50, 0.60, 0.72)
	env.ambient_light_energy = 0.10
	env.volumetric_fog_density = 0.007
	env.volumetric_fog_albedo = Color(0.92, 0.95, 1.0)
	env.volumetric_fog_length = 18.0
	dust(root, Vector3(1.2, 1.5, -0.8), Vector3(3.2, 1.3, 2.6), 110)
	# three gulls that cross the strip of sky over the lane every so often
	var c := at(Vector3(ARCH_X, 0, NORTH - THICK), LANE_YAW) * Vector3(-9.0, 0, -15.0)
	gulls(root, c, [Color(8.5, 7.0, 0.0, 0.32), Color(9.6, 7.5, 0.05, 0.32), Color(10.7, 8.0, 0.10, 0.32)])
