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
	[0.255, 0.44, 0.9, 0.985], [0.268, 0.425, 0.72, 0.885], [0.15, 0.3, 0.985, 0.995], [0.25, 0.42, 0.58, 0.92],
	[0.264, 0.385, 0.545, 0.575], [0.265, 0.42, 0.72, 0.885], [0.255, 0.4, 0.91, 0.98], [0.275, 0.43, 0.9, 0.975],
	[0.34, 0.47, 0.67, 0.87], [0.235, 0.42, 0.87, 0.975], [0.295, 0.435, 0.715, 0.845], [0.03, 0.085, 0.245, 0.25],
	[0.14, 0.25, 0.375, 0.385], [0.335, 0.425, 0.46, 0.47], [0.3, 0.365, 0.93, 0.955], [0.29, 0.44, 0.7, 0.88],
]
## Where the gaps before, between and behind the doors are, in metres from the middle of
## the car. As in real ones a door begins behind the front wheel and is 1.1 to 1.4 m wide,
## those at the back 0.85 to 1 m; the seats in CarKit fit them.
const DOORS: Array[Array] = [
	[-0.9, 0.27, 1.24], [-0.92, 0.3, 1.28], [-1.62, -0.52], [-0.86, 0.5],
	[-1.12, 0.16], [-0.94, 0.32, 1.36], [-1.0, 0.16, 1.12], [-0.9, 0.32, 1.26],
	[-0.66, 0.74], [-0.74, 0.56], [-0.94, 0.22, 1.26], [-2.98, -1.9],
	[-1.9, -0.86], [-0.68, 0.62], [-0.93, 0.16, 1.04], [-0.94, 0.32, 1.42],
]
## Side windows, in metres from the middle as well: from where to where one goes at its
## foot, and then at its top. The posts between them stand on the gaps of the doors.
const SIDES: Array[Array] = [
	[[-0.8, 0.235, -0.17, 0.235], [0.305, 1.35, 0.305, 1.06]], # Plover
	[[-0.8, 0.265, -0.27, 0.265], [0.335, 1.55, 0.335, 1.0]], # Heron
	[[-1.72, -0.585, -1.0, -0.585]], # Dray
	[[-0.72, 0.465, -0.22, 0.24], [0.535, 1.2, 0.31, 0.34]], # Skiff
	[[-1.02, 0.125, -0.5, 0.125]], # Tiller
	[[-0.82, 0.285, -0.27, 0.285], [0.355, 1.65, 0.355, 1.02]], # Police car
	[[-0.92, 0.125, -0.42, 0.125], [0.195, 1.085, 0.195, 1.085], [1.155, 2.25, 1.155, 1.93]], # Moraine
	[[-0.78, 0.285, -0.22, 0.285], [0.355, 1.225, 0.355, 1.225], [1.295, 2.05, 1.295, 1.76]], # Curlew
	[[-0.56, 0.705, -0.03, 0.42], [0.775, 1.55, 0.49, 0.74]], # Kestrel
	[[-0.64, 0.525, -0.18, 0.525], [0.595, 1.35, 0.595, 1.12]], # Wren
	[[-0.8, 0.185, -0.24, 0.185], [0.255, 1.5, 0.255, 1.04]], # Taxi
	[[-3.05, -1.95, -2.75, -1.95]], # Barrow
	[[-2.05, -0.93, -1.45, -0.93]], # Ambulance
	[], # Tern
	[[-0.8, 0.125, -0.55, 0.125], [0.195, 1.005, 0.195, 1.005], [1.075, 1.9, 1.075, 1.82]], # Fell
	[[-0.82, 0.285, -0.2, 0.285], [0.355, 1.48, 0.355, 0.88], [1.56, 1.82, 0.93, 1.02]], # Regent
]
## How high the body is where the cabin begins and where it ends.
const BELT: Array[Vector2] = [Vector2(0.935, 0.93), Vector2(0.94, 0.997), Vector2(1.12, 1.092), Vector2(0.83, 0.895), Vector2(1.2, 1.2), Vector2(0.95, 1.006),
		Vector2(1.13, 1.069), Vector2(0.94, 0.945), Vector2(0.95, 0.986), Vector2(0.965, 0.912), Vector2(0.91, 0.944), Vector2(1.36, 1.36),
		Vector2(1.23, 1.226), Vector2(0.885, 0.882), Vector2(1.15, 1.15), Vector2(0.96, 0.998)]
## How wide the roof is, as a share of the car.
const ROOF_WIDE: Array[float] = [0.75, 0.75, 0.92, 0.71, 0.84, 0.75, 0.84, 0.76, 0.74, 0.76, 0.78, 0.93, 0.93, 0.74, 0.9, 0.75]
## How far up to the roof the side windows go, and the windscreen: 1 would be the roof itself.
## In a van there is sheet metal above them.
const SIDE_TOP: Array[float] = [0.91, 0.91, 0.62, 0.9, 0.88, 0.91, 0.87, 0.91, 0.91, 0.91, 0.91, 0.82, 0.85, 0.91, 0.86, 0.91]
const SCREEN_TOP: Array[float] = [0.93, 0.93, 0.78, 0.93, 0.92, 0.93, 0.92, 0.93, 0.93, 0.93, 0.93, 0.9, 0.92, 0.93, 0.9, 0.93]
const BOXY: Array[int] = [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE, CarDB.FELL, CarDB.MORAINE, CarDB.TILLER]
const TRUCKS: Array[int] = [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE]

static var _panes: Array[Array] = [] ## of each model, by number: four corners, or nothing


## The four corners of the cabin on the right side: at the foot of the windscreen, at
## both ends of the roof, and at the foot of the rear window.
static func corners(m: int) -> PackedVector3Array:
	var long := CarDB.HALF_LONG[m] * 2.0
	var wide := CarDB.HALF_WIDE[m]
	var cab: Array = CABINS[m]
	var up := wide * ROOF_WIDE[m]
	var lo := wide * (0.95 if m in BOXY else 0.93)
	var roof := roof_of(m) - 0.05
	return PackedVector3Array([Vector3(lo, BELT[m].x - 0.02, (cab[0] - 0.5) * long), Vector3(up, roof, (cab[1] - 0.5) * long),
			Vector3(up, roof, (cab[2] - 0.5) * long), Vector3(lo, BELT[m].y - 0.02, (cab[3] - 0.5) * long)])


## The cab of a truck is lower than the box behind it.
static func roof_of(m: int) -> float:
	return 2.32 if m == CarDB.BARROW else (2.1 if m == CarDB.AMBULANCE else CarDB.HIGH[m])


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
	out[WINDSCREEN] = _within([p[0], p[0] * f, p[1] * f, p[1]], 0.045, 0.07, 0.955, SCREEN_TOP[m])
	if m not in TRUCKS:
		out[REAR] = _within([p[3] * f, p[3], p[2], p[2] * f], 0.07, 0.12, 0.93, 0.88)
	for k in SIDES[m].size():
		var e: Array = SIDES[m][k]
		var q := PackedVector3Array([_at(p[0], p[3], e[1]), _at(p[0], p[3], e[0]), _at(p[1], p[2], e[2]), _at(p[1], p[2], e[3])])
		out[2 + k * 2] = _within(q, 0.0, 0.09, 1.0, SIDE_TOP[m])
		out[3 + k * 2] = _within([q[1] * f, q[0] * f, q[3] * f, q[2] * f], 0.0, 0.09, 1.0, SIDE_TOP[m])
	return out


## Where the line from one corner to another is that far back.
static func _at(a: Vector3, b: Vector3, z: float) -> Vector3:
	return a.lerp(b, (z - a.z) / (b.z - a.z))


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
