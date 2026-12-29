class_name ArchSpatial
extends RefCounted
## The gameplay boxes as solids, with the questions the builders ask: is this point inside one, where is the
## floor under it, is there a roof over it. Boxes are indexed on a 4 m grid of the ground plan.

const CELL := 4.0

var mins: PackedVector3Array = []
var maxs: PackedVector3Array = []
var glass_min: PackedVector3Array = []
var glass_max: PackedVector3Array = []
var _grid: Dictionary = {}

func add(mn: Vector3, mx: Vector3) -> int:
	var i := mins.size()
	mins.append(mn)
	maxs.append(mx)
	for gx in range(int(floorf(mn.x / CELL)), int(floorf((mx.x - 0.0001) / CELL)) + 1):
		for gz in range(int(floorf(mn.z / CELL)), int(floorf((mx.z - 0.0001) / CELL)) + 1):
			var k := Vector2i(gx, gz)
			if not _grid.has(k):
				_grid[k] = []
			(_grid[k] as Array).append(i)
	return i

func add_glass(mn: Vector3, mx: Vector3) -> void:
	glass_min.append(mn)
	glass_max.append(mx)

var _none: Array = []

func _cell(x: float, z: float) -> Array:
	return _grid.get(Vector2i(int(floorf(x / CELL)), int(floorf(z / CELL))), _none)

## Index of a box containing the point, or -1. `skip` leaves one box out; `below` only looks at lower indices.
func solid_at(x: float, y: float, z: float, skip: int = -1, below: int = 0x7fffffff) -> int:
	for i: int in _cell(x, z):
		if i == skip or i >= below:
			continue
		var a := mins[i]
		var b := maxs[i]
		if x > a.x and x < b.x and z > a.z and z < b.z and y > a.y and y < b.y:
			return i
	return -1

func is_open(p: Vector3) -> bool:
	return solid_at(p.x, p.y, p.z) < 0

## Top of the highest box under the point (the floor someone at y would stand on), or -INF.
func floor_below(x: float, y: float, z: float) -> float:
	var best := -INF
	for i: int in _cell(x, z):
		var a := mins[i]
		var b := maxs[i]
		if x > a.x and x < b.x and z > a.z and z < b.z and b.y <= y + 0.001 and b.y > best:
			best = b.y
	return best

## Underside of the lowest box over the point, or INF.
func ceil_above(x: float, y: float, z: float) -> float:
	var best := INF
	for i: int in _cell(x, z):
		var a := mins[i]
		var b := maxs[i]
		if x > a.x and x < b.x and z > a.z and z < b.z and a.y >= y - 0.001 and a.y < best:
			best = a.y
	return best

## Is there a roof of any kind over this point: a solid box, or what is left of a glass one?
func roofed(x: float, y: float, z: float) -> bool:
	if ceil_above(x, y, z) < INF:
		return true
	for i in glass_min.size():
		var a := glass_min[i]
		var b := glass_max[i]
		if x >= a.x and x <= b.x and z >= a.z and z <= b.z and a.y >= y - 0.02:
			return true
	return false

## Height of the ground at a point beside a wall that rises from y0: climbs out of whatever is buried there.
## NAN when the wall is buried to `top`.
func street(x: float, z: float, y0: float, top: float) -> float:
	var y := y0 + 0.5
	for _g in 8:
		var i := solid_at(x, y, z)
		if i < 0:
			break
		y = maxs[i].y + 0.05
	if y > top - 1.0:
		return NAN
	var f := floor_below(x, y, z)
	return maxf(f, y0 - 3.0) if f > -INF else y0

## Is this rectangle of a box face out of sight: wholly inside other boxes, or lying on the face of an earlier box?
## axis 0: plane of x, (a, b) = (z, y). axis 1: plane of y, (a, b) = (x, z). axis 2: plane of z, (a, b) = (x, y).
## Only says yes when the centre and all four corners agree, so a face half behind a crate is still drawn.
func face_hidden(skip: int, axis: int, dir: int, plane: float, a0: float, a1: float, b0: float, b1: float) -> bool:
	var ia := minf(0.12, (a1 - a0) * 0.2)
	var ib := minf(0.12, (b1 - b0) * 0.2)
	var as_ := [(a0 + a1) * 0.5, a0 + ia, a1 - ia, a0 + ia, a1 - ia]
	var bs := [(b0 + b1) * 0.5, b0 + ib, b0 + ib, b1 - ib, b1 - ib]
	var buried := true
	var lying := true
	for i in 5:
		var a: float = as_[i]
		var b: float = bs[i]
		var o := plane + dir * 0.04
		var n := plane - dir * 0.02
		var po := Vector3(o, b, a) if axis == 0 else (Vector3(a, o, b) if axis == 1 else Vector3(a, b, o))
		var pn := Vector3(n, b, a) if axis == 0 else (Vector3(a, n, b) if axis == 1 else Vector3(a, b, n))
		if buried and solid_at(po.x, po.y, po.z, skip) < 0:
			buried = false
		if lying and solid_at(pn.x, pn.y, pn.z, skip, skip) < 0:
			lying = false
		if not buried and not lying:
			return false
	return true
