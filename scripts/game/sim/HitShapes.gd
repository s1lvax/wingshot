class_name HitShapes
extends RefCounted
## What a bullet can hit on a player: a handful of capsules, each tagged head, body or leg.
## A set of shapes is a PackedFloat32Array, eight numbers per capsule: zone, ax, ay, az, bx, by, bz, radius
## (world space). The host keeps them for the last second so a shot is judged where the target was on the
## shooter's screen. Shapes come from the character's own hit areas when it has them (from_avatar), and from
## the built-in figure below otherwise (headless server, tests). One figure for every skin.

enum { HEAD, BODY, LEG }
const ZONE_NAMES: Array[String] = ["head", "body", "leg"]
const STRIDE := 8

## Standing figure, 1.82 m, facing -Z: [zone, ax, ay, az, bx, by, bz, radius]. The head joint is at 1.611 m.
const FIGURE: Array = [
	[HEAD, 0.0, 1.62, 0.0, 0.0, 1.70, 0.0, 0.15],
	[BODY, 0.0, 1.10, 0.0, 0.0, 1.36, 0.0, 0.24],   # chest
	[BODY, -0.07, 0.94, 0.0, 0.07, 0.94, 0.0, 0.21], # stomach and hips
	[BODY, -0.28, 1.40, 0.0, -0.30, 0.98, -0.06, 0.085], # arms: counted as body
	[BODY, 0.28, 1.40, 0.0, 0.30, 0.98, -0.06, 0.085],
	[LEG, -0.11, 0.84, 0.0, -0.13, 0.12, 0.0, 0.115],
	[LEG, 0.11, 0.84, 0.0, 0.13, 0.12, 0.0, 0.115],
]

# Result of the last raycast()
static var hit_t: float = 0.0
static var hit_zone: int = BODY

static func zone_name(z: int) -> String:
	return ZONE_NAMES[clampi(z, 0, 2)]

## The damage zone for a name a character's hit area carries (head, chest, stomach, arm, leg).
static func zone_from_name(zone: String) -> int:
	if zone == "head":
		return HEAD
	if zone == "leg":
		return LEG
	return BODY

## The built-in figure at a place: squashed to the body's height when crouched (1.15 m) or sliding (0.85 m).
static func figure(pos: Vector3, yaw: float, crouching: bool, sliding: bool) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(FIGURE.size() * STRIDE)
	var k := MoveSim.height_for(crouching, sliding) / MoveSim.PLAYER_HEIGHT
	var c := cos(yaw)
	var s := sin(yaw)
	var o := 0
	for cap: Array in FIGURE:
		var ax: float = cap[1]
		var az: float = cap[3]
		var bx: float = cap[4]
		var bz: float = cap[6]
		out[o] = cap[0]
		out[o + 1] = pos.x + ax * c + az * s
		out[o + 2] = pos.y + float(cap[2]) * k
		out[o + 3] = pos.z - ax * s + az * c
		out[o + 4] = pos.x + bx * c + bz * s
		out[o + 5] = pos.y + float(cap[5]) * k
		out[o + 6] = pos.z - bx * s + bz * c
		out[o + 7] = cap[7]
		o += STRIDE
	return out

## Reads a character's hit areas (Area3D with meta "hit_zone", as the CHARS contract describes) into a shape set.
## Call it once a tick on the host after the character has been posed; pass the list from find_hit_areas().
static func from_areas(areas: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for area: Area3D in areas:
		if not is_instance_valid(area) or area.collision_layer == 0:
			continue
		var zone := zone_from_name(str(area.get_meta("hit_zone", "body")))
		for ch in area.get_children():
			var cs := ch as CollisionShape3D
			if cs == null or cs.disabled or cs.shape == null:
				continue
			var xf := cs.global_transform
			var half := 0.0
			var r := 0.1
			var axis := xf.basis.y.normalized()
			if cs.shape is CapsuleShape3D:
				r = cs.shape.radius
				half = maxf(0.0, cs.shape.height * 0.5 - r)
			elif cs.shape is SphereShape3D:
				r = cs.shape.radius
			elif cs.shape is CylinderShape3D:
				r = cs.shape.radius
				half = maxf(0.0, cs.shape.height * 0.5 - r)
			elif cs.shape is BoxShape3D:
				# ponytail: a box is read as the capsule that fits its longest side; exact boxes if a skin ever needs them
				var sz: Vector3 = cs.shape.size
				var long_i := sz.max_axis_index()
				axis = xf.basis[long_i].normalized()
				var other := [sz.x, sz.y, sz.z]
				other.remove_at(long_i)
				r = (float(other[0]) + float(other[1])) * 0.25
				half = maxf(0.0, sz[long_i] * 0.5 - r)
			else:
				continue
			var a := xf.origin - axis * half
			var b := xf.origin + axis * half
			out.append_array(PackedFloat32Array([zone, a.x, a.y, a.z, b.x, b.y, b.z, r]))
	return out

static func find_hit_areas(root: Node) -> Array:
	var out: Array = []
	for n in root.find_children("*", "Area3D", true, false):
		if n.has_meta("hit_zone"):
			out.append(n)
	return out

## Moves a whole shape set (used to slide a sampled pose to where the body was at the rewound time).
static func shifted(shapes: PackedFloat32Array, by: Vector3) -> PackedFloat32Array:
	var out := shapes.duplicate()
	var i := 0
	while i < out.size():
		out[i + 1] += by.x; out[i + 2] += by.y; out[i + 3] += by.z
		out[i + 4] += by.x; out[i + 5] += by.y; out[i + 6] += by.z
		i += STRIDE
	return out

## Nearest capsule a ray meets within max_dist; `pad` fattens every capsule (the forgiving rifles).
## True on a hit: distance in hit_t, zone in hit_zone.
static func raycast(shapes: PackedFloat32Array, origin: Vector3, dir: Vector3, max_dist: float, pad: float = 0.0) -> bool:
	var best := max_dist
	var found := false
	var i := 0
	while i < shapes.size():
		var t := _ray_capsule(origin, dir, Vector3(shapes[i + 1], shapes[i + 2], shapes[i + 3]), Vector3(shapes[i + 4], shapes[i + 5], shapes[i + 6]), shapes[i + 7] + pad)
		if t >= 0.0 and t < best:
			best = t
			hit_zone = int(shapes[i])
			found = true
		i += STRIDE
	hit_t = best
	return found

static func _ray_sphere(o: Vector3, d: Vector3, c: Vector3, r: float) -> float:
	var oc := o - c
	var b := oc.dot(d)
	var cc := oc.dot(oc) - r * r
	if cc <= 0.0:
		return 0.0
	var h := b * b - cc
	if h < 0.0:
		return -1.0
	var t := -b - sqrt(h)
	return t if t >= 0.0 else -1.0

## Distance along a unit ray to a capsule (segment a-b, radius r), 0 when it starts inside, -1 on a miss.
static func _ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ba := b - a
	var baba := ba.dot(ba)
	if baba < 1e-10:
		return _ray_sphere(o, d, a, r)
	var oa := o - a
	var bard := ba.dot(d)
	var baoa := ba.dot(oa)
	var rdoa := d.dot(oa)
	var oaoa := oa.dot(oa)
	var qa := baba - bard * bard
	var qb := baba * rdoa - baoa * bard
	var qc := baba * oaoa - baoa * baoa - r * r * baba
	var best := -1.0
	if qa > 1e-10:
		var h := qb * qb - qa * qc
		if h >= 0.0:
			var t := (-qb - sqrt(h)) / qa
			var y := baoa + t * bard
			if y > 0.0 and y < baba and t >= 0.0:
				return t
	# The round ends
	var t1 := _ray_sphere(o, d, a, r)
	var t2 := _ray_sphere(o, d, b, r)
	if t1 >= 0.0:
		best = t1
	if t2 >= 0.0 and (best < 0.0 or t2 < best):
		best = t2
	if best < 0.0 and qc <= 0.0:
		# Started inside the tube part
		var y0 := baoa
		if y0 > 0.0 and y0 < baba:
			return 0.0
	return best
