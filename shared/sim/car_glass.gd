class_name CarGlass
extends RefCounted
## The windows of the cars: where they are, for drawing them and for finding out which
## one a bullet or a fist goes through. A car has at most eight, one bit each: the
## windshield, the rear window, then those at the sides, right and left in turn, from
## the front to the back. They are measured on the models, see CarShapes.
##
## Places here are a car's own: x to the right, y up, -z ahead.

const MOST := 8
const WINDSHIELD := 0
const REAR := 1

static var _panes: Array[Array] = [] ## of each model, by number: four corners, or nothing


## The windows of a model by number, each as its four corners, anticlockwise from outside
## and beginning at the lower left. Empty where a model has none with that number.
static func panes(m: int) -> Array:
	if _panes.is_empty():
		var all: Array[Array] = []
		for of: Dictionary in CarShapes.ALL:
			all.append((of.panes as Array).map(func(q: Array) -> PackedVector3Array: return PackedVector3Array(q)))
		_panes = all
	return _panes[m]


## A place in the world as the car has it, for one that stands upright.
static func to_car(s: Vector4, at: Vector3) -> Vector3:
	return Vector3(at.x - s.x, at.y - s.y, at.z - s.z).rotated(Vector3.UP, -s.w)


## Which windows something flies through, as bits. `from` and `dir` are the car's own.
static func through(m: int, from: Vector3, dir: Vector3, reach: float) -> int:
	var hit := 0
	var all := panes(m)
	for k in MOST:
		var p: PackedVector3Array = all[k]
		if p.is_empty():
			continue
		var n := (p[1] - p[0]).cross(p[3] - p[0])
		var down := dir.dot(n)
		if absf(down) < 1e-6:
			continue
		var t := (p[0] - from).dot(n) / down
		if t < 0.0 or t > reach:
			continue
		var at := from + dir * t
		var inside := true
		for i in 4:
			inside = inside and (p[(i + 1) & 3] - p[i]).cross(at - p[i]).dot(n) > 0.0
		if inside:
			hit |= 1 << k
	return hit


## The one next to a place, as its bit, or 0 if none is as near as `within`.
static func next_to(m: int, at: Vector3, within: float) -> int:
	var best := 0
	var all := panes(m)
	for k in MOST:
		var p: PackedVector3Array = all[k]
		if p.is_empty():
			continue
		var off := minf(((p[0] + p[2]) * 0.5).distance_to(at), minf(((p[0] + p[3]) * 0.5).distance_to(at), ((p[1] + p[2]) * 0.5).distance_to(at)))
		if off < within:
			within = off
			best = 1 << k
	return best
