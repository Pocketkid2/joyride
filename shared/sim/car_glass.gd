class_name CarGlass
extends RefCounted
## The windows of the cars: where they are, for drawing them and for finding out which
## one a bullet or a fist goes through. A car has at most eight, one bit each: the
## windscreen, the rear window, then those at the sides, right and left in turn, from
## the front to the back.
##
## Places here are a car's own: x to the right, y up, -z ahead.

const MOST := 8
const WINDSCREEN := 0
const REAR := 1

## Where the windscreen begins, where the roof begins, where it ends and where the rear
## window ends, as shares of the length, the front bumper first.
const CABINS: Array[Array] = [
	[0.21, 0.38, 0.84, 0.975], [0.27, 0.43, 0.7, 0.86], [0.09, 0.24, 0.985, 0.995], [0.33, 0.5, 0.64, 0.9],
	[0.25, 0.37, 0.56, 0.6], [0.27, 0.42, 0.72, 0.87], [0.22, 0.35, 0.86, 0.975], [0.26, 0.41, 0.86, 0.98],
	[0.37, 0.5, 0.66, 0.88], [0.18, 0.36, 0.84, 0.97], [0.27, 0.42, 0.72, 0.87], [0.075, 0.15, 0.25, 0.262],
	[0.1, 0.23, 0.36, 0.37], [0.33, 0.42, 0.46, 0.47], [0.27, 0.34, 0.93, 0.965], [0.3, 0.44, 0.72, 0.89],
]
## Side windows: how the glass is divided, as shares of the length of the cabin.
const SIDES: Array[Array] = [
	[[0.05, 0.5], [0.53, 0.9]], [[0.05, 0.48], [0.52, 0.94]], [[0.03, 0.26]], [[0.08, 0.92]],
	[[0.06, 0.92]], [[0.05, 0.48], [0.52, 0.94]], [[0.04, 0.36], [0.39, 0.68], [0.71, 0.95]], [[0.05, 0.38], [0.41, 0.68], [0.71, 0.93]],
	[[0.08, 0.64], [0.68, 0.86]], [[0.06, 0.62], [0.66, 0.9]], [[0.05, 0.48], [0.52, 0.94]], [[0.06, 0.9]],
	[[0.06, 0.88]], [], [[0.05, 0.42], [0.46, 0.92]], [[0.05, 0.44], [0.47, 0.84], [0.87, 0.96]],
]
## How high the body is where the cabin begins and where it ends.
const BELT: Array[Vector2] = [Vector2(0.855, 0.842), Vector2(0.835, 0.891), Vector2(1.014, 0.687), Vector2(0.74, 0.841), Vector2(1.04, 1.06), Vector2(0.87, 0.909),
		Vector2(1.032, 0.989), Vector2(0.86, 0.828), Vector2(0.861, 0.911), Vector2(0.884, 0.86), Vector2(0.86, 0.899), Vector2(1.271, 1.169),
		Vector2(1.123, 1.2), Vector2(0.792, 0.817), Vector2(1.061, 1.08), Vector2(0.88, 0.901)]
const BOXY: Array[int] = [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE, CarDB.FELL, CarDB.MORAINE]
const TRUCKS: Array[int] = [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE]

static var _panes: Array[Array] = [] ## of each model, by number: four corners, or nothing


## The four corners of the cabin on the right side: at the foot of the windscreen, at
## both ends of the roof, and at the foot of the rear window.
static func corners(m: int) -> PackedVector3Array:
	var long := CarDB.HALF_LONG[m] * 2.0
	var wide := CarDB.HALF_WIDE[m]
	var cab: Array = CABINS[m]
	var up := wide * (0.93 if m in TRUCKS else (0.86 if m in BOXY else 0.76))
	var lo := wide * (0.95 if m in BOXY else 0.93)
	var roof := roof_of(m) - 0.05
	return PackedVector3Array([Vector3(lo, BELT[m].x - 0.02, (cab[0] - 0.5) * long), Vector3(up, roof, (cab[1] - 0.5) * long),
			Vector3(up, roof, (cab[2] - 0.5) * long), Vector3(lo, BELT[m].y - 0.02, (cab[3] - 0.5) * long)])


## The cab of a truck is lower than the box behind it.
static func roof_of(m: int) -> float:
	return 2.35 if m == CarDB.BARROW else (2.1 if m == CarDB.AMBULANCE else CarDB.HIGH[m])


## The windows of a model by number, each as its four corners, anticlockwise from outside
## and beginning at the lower left. Empty where a model has none with that number.
static func panes(m: int) -> Array:
	if _panes.is_empty():
		var all: Array[Array] = []
		for n in CarDB.COUNT:
			all.append(_measure(n))
		_panes = all
	return _panes[m]


static func _measure(m: int) -> Array:
	var out := []
	for k in MOST:
		out.append(PackedVector3Array())
	var p := corners(m)
	var f := Vector3(-1, 1, 1)
	if m == CarDB.TERN: # only a screen
		out[WINDSCREEN] = PackedVector3Array([p[0], p[0] * f, p[1] * f, p[1]])
		return out
	out[WINDSCREEN] = _within([p[0], p[0] * f, p[1] * f, p[1]], 0.045, 0.07, 0.955, 0.93)
	if m not in TRUCKS:
		out[REAR] = _within([p[3] * f, p[3], p[2], p[2] * f], 0.07, 0.12, 0.93, 0.88)
	for k in SIDES[m].size():
		var e: Array = SIDES[m][k]
		var q := PackedVector3Array([p[0].lerp(p[3], e[1]), p[0].lerp(p[3], e[0]), p[1].lerp(p[2], e[0]), p[1].lerp(p[2], e[1])])
		out[2 + k * 2] = _within(q, 0.0, 0.09, 1.0, 0.91)
		out[3 + k * 2] = _within([q[1] * f, q[0] * f, q[3] * f, q[2] * f], 0.0, 0.09, 1.0, 0.91)
	return out


static func _within(p: Array, u0: float, v0: float, u1: float, v1: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for q: Vector2 in [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]:
		out.append((p[0] as Vector3).lerp(p[1], q.x).lerp((p[3] as Vector3).lerp(p[2], q.x), q.y))
	return out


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
