class_name CarKit
extends RefCounted
## The sixteen cars, each in two shapes: one for near by, with doors, lamps, mirrors
## and spokes, and a plain one for further off.
##
## A body is given as its side view: height over length, nose first, 0 the front bumper
## and 1 the back. The cabin that stands on it as where the windscreen begins, where
## the roof begins, where it ends and where the rear window ends.

enum { FIXED, PAINT, GLASS, HEAD, TAIL, WHEEL, SIREN_L, SIREN_R }

const FAR_FROM := 55.0 ## metres from which the plain shape will do

const BODIES: Array[Array] = [
	[[0.0, 0.5], [0.03, 0.68], [0.12, 0.78], [0.24, 0.88], [0.6, 0.93], [0.93, 0.94], [0.985, 0.82], [1.0, 0.55]], # Plover
	[[0.0, 0.48], [0.025, 0.66], [0.13, 0.76], [0.28, 0.84], [0.55, 0.88], [0.78, 0.9], [0.95, 0.88], [0.99, 0.78], [1.0, 0.52]], # Heron
	[[0.0, 0.55], [0.02, 0.86], [0.08, 1.0], [0.15, 1.1], [0.5, 1.12], [0.97, 1.12], [1.0, 0.6]], # Dray
	[[0.0, 0.36], [0.03, 0.5], [0.12, 0.6], [0.33, 0.74], [0.6, 0.8], [0.8, 0.86], [0.96, 0.83], [0.99, 0.72], [1.0, 0.45]], # Skiff
	[[0.0, 0.58], [0.015, 0.88], [0.08, 0.98], [0.25, 1.04], [0.6, 1.06], [0.98, 1.06], [1.0, 0.6]], # Tiller
	[[0.0, 0.48], [0.025, 0.7], [0.13, 0.79], [0.27, 0.87], [0.55, 0.91], [0.78, 0.92], [0.95, 0.9], [0.99, 0.8], [1.0, 0.52]], # Police car
	[[0.0, 0.58], [0.02, 0.86], [0.09, 0.98], [0.24, 1.04], [0.6, 1.07], [0.95, 1.07], [0.99, 0.94], [1.0, 0.6]], # Moraine
	[[0.0, 0.48], [0.025, 0.68], [0.13, 0.78], [0.26, 0.86], [0.6, 0.9], [0.95, 0.91], [0.99, 0.8], [1.0, 0.52]], # Curlew
	[[0.0, 0.5], [0.015, 0.72], [0.1, 0.79], [0.36, 0.86], [0.6, 0.88], [0.8, 0.92], [0.97, 0.9], [1.0, 0.56]], # Kestrel
	[[0.0, 0.5], [0.04, 0.72], [0.13, 0.84], [0.22, 0.92], [0.6, 0.95], [0.94, 0.95], [0.99, 0.8], [1.0, 0.55]], # Wren
	[[0.0, 0.48], [0.025, 0.68], [0.13, 0.78], [0.27, 0.86], [0.55, 0.9], [0.78, 0.91], [0.95, 0.89], [0.99, 0.78], [1.0, 0.52]], # Taxi
	[[0.0, 0.7], [0.012, 1.1], [0.05, 1.24], [0.13, 1.34], [0.24, 1.36], [0.27, 1.1], [0.99, 1.1], [1.0, 0.7]], # Barrow
	[[0.0, 0.62], [0.02, 0.98], [0.08, 1.1], [0.15, 1.18], [0.3, 1.2], [0.98, 1.2], [1.0, 0.65]], # Ambulance
	[[0.0, 0.42], [0.025, 0.6], [0.13, 0.7], [0.32, 0.79], [0.6, 0.84], [0.8, 0.87], [0.95, 0.85], [0.99, 0.74], [1.0, 0.48]], # Tern
	[[0.0, 0.62], [0.015, 0.94], [0.06, 1.02], [0.26, 1.06], [0.6, 1.08], [0.97, 1.08], [1.0, 0.64]], # Fell
	[[0.0, 0.5], [0.015, 0.76], [0.1, 0.83], [0.3, 0.88], [0.6, 0.91], [0.82, 0.92], [0.97, 0.88], [1.0, 0.54]], # Regent
]
const CABINS: Array[Array] = [
	[0.21, 0.38, 0.84, 0.975], [0.27, 0.43, 0.7, 0.86], [0.09, 0.24, 0.985, 0.995], [0.33, 0.5, 0.64, 0.9],
	[0.25, 0.37, 0.56, 0.6], [0.27, 0.42, 0.72, 0.87], [0.22, 0.35, 0.86, 0.975], [0.26, 0.41, 0.86, 0.98],
	[0.37, 0.5, 0.66, 0.88], [0.18, 0.36, 0.84, 0.97], [0.27, 0.42, 0.72, 0.87], [0.075, 0.15, 0.25, 0.262],
	[0.1, 0.23, 0.36, 0.37], [0.33, 0.45, 0.46, 0.47], [0.27, 0.34, 0.93, 0.965], [0.3, 0.44, 0.72, 0.89],
]
## Side windows: how the glass is divided, as shares of the length of the cabin.
const SIDES: Array[Array] = [
	[[0.05, 0.5], [0.53, 0.9]], [[0.05, 0.48], [0.52, 0.94]], [[0.03, 0.26]], [[0.08, 0.92]],
	[[0.06, 0.92]], [[0.05, 0.48], [0.52, 0.94]], [[0.04, 0.36], [0.39, 0.68], [0.71, 0.95]], [[0.05, 0.38], [0.41, 0.68], [0.71, 0.93]],
	[[0.08, 0.64], [0.68, 0.86]], [[0.06, 0.62], [0.66, 0.9]], [[0.05, 0.48], [0.52, 0.94]], [[0.06, 0.9]],
	[[0.06, 0.88]], [], [[0.05, 0.42], [0.46, 0.92]], [[0.05, 0.44], [0.47, 0.84], [0.87, 0.96]],
]
const WHEEL_R: Array[float] = [0.31, 0.33, 0.35, 0.34, 0.39, 0.34, 0.38, 0.33, 0.35, 0.28, 0.33, 0.43, 0.38, 0.32, 0.42, 0.36]
const SPOKES: Array[int] = [5, 10, 6, 5, 6, 8, 5, 7, 5, 4, 8, 6, 6, 9, 6, 12]

static var _near: Array[ArrayMesh] = []
static var _far: Array[ArrayMesh] = []
static var _toys: Array[Array] = [] ## for each model: corners, normals, colours, parts, triangles


static func forget() -> void:
	_near.clear()
	_far.clear()


static func near(m: int) -> ArrayMesh:
	if _near.is_empty():
		for n in CarDB.COUNT:
			_near.append(MeshKit.to_mesh(CarKit.new()._build(n, false), Looks.material("car")))
	return _near[m]


static func far(m: int) -> ArrayMesh:
	if _far.is_empty():
		for n in CarDB.COUNT:
			_far.append(MeshKit.to_mesh(CarKit.new()._build(n, true), Looks.material("car")))
	return _far[m]


## The plainest shape of all, as bare arrays: the cars parked in the distance are put
## together to one mesh by the threads that build the streets.
static func toy(m: int) -> Array:
	return _toys[m]


static func prepare() -> void:
	if not _toys.is_empty():
		return
	var all: Array[Array] = []
	for n in CarDB.COUNT:
		var kit := CarKit.new()
		kit._toy(n)
		all.append([kit.k.v, kit.k.n, kit.k.c, kit.k.uv, kit.k.idx])
	_toys = all


func _toy(m: int) -> void:
	_long = CarDB.HALF_LONG[m] * 2.0
	_wide = CarDB.HALF_WIDE[m]
	_high = CarDB.HIGH[m]
	_body = BODIES[m]
	_is(PAINT)
	var rows: Array[PackedVector3Array] = []
	for t: float in [0.0, 0.03, 0.3, 0.92, 1.0]:
		var y := _top(t)
		var w := _wide * _narrow(t)
		rows.append(PackedVector3Array([Vector3(w, 0.28, _z(t)), Vector3(w, y - 0.06, _z(t)), Vector3(w * 0.9, y, _z(t)), Vector3(-w * 0.9, y, _z(t)), Vector3(-w, y - 0.06, _z(t)), Vector3(-w, 0.28, _z(t))]))
	_loft(rows, Color.WHITE)
	k.quad(rows[0][5], rows[0][4], rows[0][1], rows[0][0], Color.WHITE)
	k.quad(rows[4][0], rows[4][1], rows[4][4], rows[4][5], Color.WHITE)
	if m != CarDB.TERN:
		var cab: Array = CABINS[m]
		var up := _wide * 0.8
		var roof := _high if m != CarDB.BARROW else 2.35
		var lo := _wide * 0.93
		var p: Array[Vector3] = [Vector3(lo, _top(cab[0]) - 0.02, _z(cab[0])), Vector3(up, roof, _z(cab[1])), Vector3(up, roof, _z(cab[2])), Vector3(lo, _top(cab[3]) - 0.02, _z(cab[3]))]
		k.quad(p[2] * FLIP, p[2], p[1], p[1] * FLIP, Color.WHITE)
		_is(GLASS)
		k.quad(p[1] * FLIP, p[1], p[0], p[0] * FLIP, _glass)
		k.quad(p[3] * FLIP, p[3], p[2], p[2] * FLIP, _glass)
		k.quad(p[3], p[0], p[1], p[2], _glass)
		k.quad(p[0] * FLIP, p[3] * FLIP, p[2] * FLIP, p[1] * FLIP, _glass)
	if m == CarDB.BARROW or m == CarDB.AMBULANCE:
		_is(FIXED)
		k.at_box(Vector3(0, (1.05 + _high) * 0.5, _z(0.64)), Vector3(_wide, (_high - 1.05) * 0.5, _long * 0.35), MeshKit.hex("e4e0d4"))
	_is(FIXED)
	for s: float in [-1.0, 1.0]:
		for f: float in [-1.0, 1.0]:
			k.at_box(Vector3(s * (_wide - 0.1), WHEEL_R[m], f * CarDB.BASE[m] * 0.5), Vector3(0.12, WHEEL_R[m], WHEEL_R[m] * 0.9), _black, Vector2(1.0, 0.6))


var k := MeshKit.new()
var _long := 0.0
var _wide := 0.0
var _high := 0.0
var _body: Array = []
var _dark := MeshKit.hex("17191b")
var _black := MeshKit.hex("0b0c0d")
var _glass := MeshKit.hex("141c20")
var _chrome := MeshKit.hex("b9bec1")
const FLIP := Vector3(-1, 1, 1)


func _z(t: float) -> float:
	return (t - 0.5) * _long


## How high the body is at a share of its length.
func _top(t: float) -> float:
	for i in _body.size() - 1:
		if _body[i + 1][0] >= t:
			return lerpf(_body[i][1], _body[i + 1][1], (t - _body[i][0]) / maxf(_body[i + 1][0] - _body[i][0], 0.001))
	return _body[_body.size() - 1][1]


## And how wide, as a share: noses and tails are narrower.
func _narrow(t: float) -> float:
	return 1.0 - 0.13 * pow(clampf(1.0 - t / 0.16, 0.0, 1.0), 2.0) - 0.09 * pow(clampf((t - 0.88) / 0.12, 0.0, 1.0), 2.0)


func _is(part: int) -> void:
	k.tag1 = Vector2(part, 0)


## A box on the car, and its twin on the other side.
func _pair(at: Vector3, half: Vector3, col: Color, top := Vector2.ONE) -> void:
	k.at_box(at, half, col, top)
	k.at_box(at * FLIP, half, col, top)


func _build(m: int, plain: bool) -> Array:
	_long = CarDB.HALF_LONG[m] * 2.0
	_wide = CarDB.HALF_WIDE[m]
	_high = CarDB.HIGH[m]
	_body = BODIES[m]
	_shell(m, plain)
	if m != CarDB.TERN:
		_cabin(m, plain)
	if plain:
		_plain_lights()
	else:
		_face(m)
		_flanks(m)
	_extras(m, plain)
	_wheels(m, plain)
	return k.arrays()


## The body: rings across it, one behind the other, with round shoulders.
func _shell(m: int, plain: bool) -> void:
	_is(PAINT)
	var square := m in [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE, CarDB.FELL, CarDB.TILLER]
	var stops := PackedFloat32Array()
	for p: Array in _body:
		stops.append(p[0])
	if not plain: # a few more, so that the curves are round
		for t: float in [0.06, 0.18, 0.4, 0.7, 0.9]:
			stops.append(t)
		stops.sort()
	var rows: Array[PackedVector3Array] = []
	for t in stops:
		var y := _top(t)
		var w := _wide * _narrow(t)
		var z := _z(t)
		var row := PackedVector3Array()
		var half: Array[Vector2]
		if plain:
			half = [Vector2(0.95, 0.26), Vector2(1.0, lerpf(0.26, y, 0.55)), Vector2(0.9 if not square else 0.95, y)]
		elif square:
			half = [Vector2(0.94, 0.27), Vector2(0.99, 0.42), Vector2(1.0, lerpf(0.42, y, 0.6)), Vector2(0.985, y - 0.07), Vector2(0.95, y - 0.012), Vector2(0.6, y)]
		else:
			half = [Vector2(0.93, 0.22), Vector2(0.985, 0.36), Vector2(1.0, lerpf(0.36, y, 0.5)), Vector2(0.985, lerpf(0.36, y, 0.78)), Vector2(0.94, y - 0.045), Vector2(0.86, y - 0.008), Vector2(0.5, y + 0.012)]
		for q in half:
			row.append(Vector3(q.x * w, q.y, z))
		for i in range(half.size() - 1, -1, -1):
			row.append(Vector3(-half[i].x * w, half[i].y, z))
		rows.append(row)
	_loft(rows, Color.WHITE)
	# Nose and tail.
	for e: int in [0, rows.size() - 1]:
		var row := rows[e]
		var mid := Vector3(0, (row[0].y + row[row.size() / 2].y) * 0.5, row[0].z)
		for i in row.size():
			var a := row[i]
			var b := row[(i + 1) % row.size()]
			if e == 0:
				k.tri(mid, b, a, Color.WHITE)
			else:
				k.tri(mid, a, b, Color.WHITE)
	# Underneath.
	_is(FIXED)
	k.at_box(Vector3(0, 0.24, 0), Vector3(_wide * 0.88, 0.06, _long * 0.47), _black)


## A skin over rings of points, from the front to the back, seen from outside; every
## corner's light is that of the curve through it.
func _loft(rows: Array[PackedVector3Array], col: Color) -> void:
	var n := rows[0].size()
	var from := k.v.size()
	for j in rows.size():
		for i in n:
			var across := rows[j][mini(i + 1, n - 1)] - rows[j][maxi(i - 1, 0)]
			var along := rows[mini(j + 1, rows.size() - 1)][i] - rows[maxi(j - 1, 0)][i]
			k.v.append(rows[j][i])
			k.n.append(across.cross(along).normalized())
			k.c.append(col)
			k.uv.append(k.tag1)
			k.uv2.append(k.tag)
	for j in rows.size() - 1:
		for i in n - 1:
			var a := from + j * n + i
			k.idx.append_array(PackedInt32Array([a, a + n, a + 1, a + 1, a + n, a + n + 1]))


## The cabin and its windows.
func _cabin(m: int, plain: bool) -> void:
	var cab: Array = CABINS[m]
	var boxy := m in [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE, CarDB.FELL, CarDB.MORAINE]
	var up := _wide * (0.93 if m in [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE] else (0.86 if boxy else 0.76))
	var roof := _high
	if m == CarDB.BARROW: # the cab is lower than the box behind it
		roof = 2.35
	elif m == CarDB.AMBULANCE:
		roof = 2.1
	elif m == CarDB.FELL:
		roof = _high - 0.02
	var ya := _top(cab[0]) - 0.02
	var yb := _top(cab[3]) - 0.02
	var lo := _wide * (0.95 if boxy else 0.93)
	_is(PAINT)
	var white := Color.WHITE
	var p: Array[Vector3] = [Vector3(lo, ya, _z(cab[0])), Vector3(up, roof - 0.05, _z(cab[1])), Vector3(up, roof - 0.05, _z(cab[2])), Vector3(lo, yb, _z(cab[3]))]
	# The roof is a little round.
	var rows: Array[PackedVector3Array] = []
	for q: Array in ([[cab[1], 0.0], [lerpf(cab[1], cab[2], 0.12), 0.045], [lerpf(cab[1], cab[2], 0.5), 0.06], [lerpf(cab[1], cab[2], 0.88), 0.045], [cab[2], 0.0]] if not plain else [[cab[1], 0.0], [cab[2], 0.0]]):
		var y: float = roof - 0.05 + q[1]
		rows.append(PackedVector3Array([Vector3(up, roof - 0.05, _z(q[0])), Vector3(up * 0.9, y + 0.0, _z(q[0])), Vector3(-up * 0.9, y + 0.0, _z(q[0])), Vector3(-up, roof - 0.05, _z(q[0]))]))
	_loft(rows, white)
	k.quad(p[1] * FLIP, p[1], p[0], p[0] * FLIP, white)
	k.quad(p[3] * FLIP, p[3], p[2], p[2] * FLIP, white)
	k.quad(p[3], p[0], p[1], p[2], white)
	k.quad(p[0] * FLIP, p[3] * FLIP, p[2] * FLIP, p[1] * FLIP, white)
	_is(GLASS)
	var rim := 0.045 if not plain else 0.05
	_pane([p[1] * FLIP, p[1], p[0], p[0] * FLIP], rim, 0.07, _glass)
	if m not in [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE]:
		_pane([p[3] * FLIP, p[3], p[2], p[2] * FLIP], 0.07, 0.12, _glass)
	for e: Array in SIDES[m]:
		var f0: float = e[0]
		var f1: float = e[1]
		var q: Array[Vector3] = [p[0].lerp(p[3], f1), p[0].lerp(p[3], f0), p[1].lerp(p[2], f0), p[1].lerp(p[2], f1)]
		_pane(q, 0.015, 0.09, _glass)
		_pane([q[1] * FLIP, q[0] * FLIP, q[3] * FLIP, q[2] * FLIP], 0.015, 0.09, _glass)
	if plain:
		return
	_is(FIXED)
	# Wipers, and the line of rubber round the windscreen.
	for s: float in [-0.45, 0.25]:
		var a := p[0].lerp(p[1], 0.05)
		var b := p[0].lerp(p[1], 0.34)
		var x := s * _wide
		var q0 := Vector3(x, a.y + 0.02, a.z - 0.02)
		var q1 := Vector3(x + 0.36, b.y + 0.02, b.z - 0.02)
		var side := Vector3(0, 0.014, 0.014)
		k.quad(q1 - side, q0 - side, q0 + side, q1 + side, _black)
	# A mirror each side.
	_is(PAINT)
	var mz := _z(lerpf(cab[0], cab[1], 0.42))
	var my := ya + 0.17
	if m in [CarDB.BARROW, CarDB.DRAY, CarDB.AMBULANCE]:
		_is(FIXED)
		_pair(Vector3(_wide + 0.13, my + 0.22, mz), Vector3(0.09, 0.2, 0.05), _dark)
		_pair(Vector3(_wide + 0.03, my + 0.1, mz), Vector3(0.08, 0.02, 0.03), _dark)
	else:
		_pair(Vector3(_wide + 0.06, my, mz), Vector3(0.1, 0.065, 0.05), white, Vector2(0.9, 0.8))
		_is(GLASS)
		_pair(Vector3(_wide + 0.06, my, mz + 0.055), Vector3(0.08, 0.05, 0.006), MeshKit.hex("8fa3ac"))


## A pane a finger's breadth in front of a four-cornered face, smaller by a share.
func _pane(p: Array, in_u: float, in_v: float, col: Color) -> void:
	var nrm: Vector3 = ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).normalized() * 0.012
	var at := func(u: float, v: float) -> Vector3:
		return (p[0] as Vector3).lerp(p[1], u).lerp((p[3] as Vector3).lerp(p[2], u), v) + nrm
	k.quad(at.call(in_u, in_v), at.call(1.0 - in_u, in_v), at.call(1.0 - in_u, 1.0 - in_v), at.call(in_u, 1.0 - in_v), col)


func _plain_lights() -> void:
	var ny := _top(0.02) - 0.14
	var ty := _top(0.985) - 0.18
	_is(HEAD)
	_pair(Vector3(_wide * 0.62, ny, _z(0.012)), Vector3(_wide * 0.18, 0.06, 0.04), MeshKit.hex("e8e2cf"))
	_is(TAIL)
	_pair(Vector3(_wide * 0.68, ty, _z(0.995)), Vector3(_wide * 0.16, 0.08, 0.04), MeshKit.hex("7a1712"))


## Lamps, grille, bumpers and plates.
func _face(m: int) -> void:
	var lamp := MeshKit.hex("efeadb")
	var red := MeshKit.hex("8a1712")
	var amber := MeshKit.hex("c8752a")
	var ny := _top(0.025) - 0.13
	var ty := _top(0.985) - 0.16
	var nose := _z(0.0)
	var tail := _z(1.0)
	var nw := _wide * _narrow(0.01)
	var tw := _wide * _narrow(0.99)
	# Bumpers, front and back.
	_is(FIXED)
	var stuff := _dark
	if m in [CarDB.KESTREL, CarDB.TILLER, CarDB.BARROW, CarDB.REGENT, CarDB.TERN]:
		stuff = _chrome
	if m in [CarDB.PLOVER, CarDB.HERON, CarDB.SKIFF, CarDB.CURLEW, CarDB.WREN]:
		_is(PAINT)
		stuff = Color.WHITE
	k.at_box(Vector3(0, 0.4, nose - 0.0), Vector3(nw * 0.985, 0.1, 0.075), stuff, Vector2(0.98, 0.8))
	k.at_box(Vector3(0, 0.42, tail + 0.0), Vector3(tw * 0.985, 0.11, 0.075), stuff, Vector2(0.98, 0.8))
	_is(FIXED)
	k.at_box(Vector3(0, 0.27, nose + 0.05), Vector3(nw * 0.9, 0.05, 0.06), _dark)
	k.at_box(Vector3(0, 0.27, tail - 0.05), Vector3(tw * 0.9, 0.06, 0.06), _dark)
	# Between the lamps.
	match m:
		CarDB.REGENT: # upright chrome bars
			k.at_box(Vector3(0, ny - 0.03, nose + 0.005), Vector3(0.34, 0.14, 0.04), _black)
			for i in 9:
				k.at_box(Vector3(-0.3 + i * 0.075, ny - 0.03, nose - 0.035), Vector3(0.012, 0.13, 0.02), _chrome)
			k.at_box(Vector3(0, ny + 0.12, nose - 0.02), Vector3(0.36, 0.018, 0.04), _chrome)
		CarDB.FELL: # seven slots
			for i in 7:
				k.at_box(Vector3(-0.27 + i * 0.09, ny - 0.02, nose + 0.0), Vector3(0.022, 0.13, 0.035), _black)
		CarDB.TILLER, CarDB.BARROW, CarDB.MORAINE:
			k.at_box(Vector3(0, ny - 0.02, nose + 0.0), Vector3(nw * 0.5, 0.15, 0.03), _black)
			for i in 3:
				k.at_box(Vector3(0, ny - 0.12 + i * 0.1, nose - 0.025), Vector3(nw * 0.5, 0.016, 0.02), _chrome if m != CarDB.MORAINE else _dark)
		CarDB.KESTREL:
			k.at_box(Vector3(0, ny + 0.0, nose + 0.01), Vector3(nw * 0.93, 0.085, 0.035), _black)
		CarDB.SKIFF:
			k.at_box(Vector3(0, 0.31, nose - 0.03), Vector3(nw * 0.6, 0.06, 0.05), _black)
			_pair(Vector3(nw * 0.78, 0.35, nose - 0.02), Vector3(0.12, 0.05, 0.06), _black)
		_:
			k.at_box(Vector3(0, ny - 0.05, nose + 0.01), Vector3(nw * 0.42, 0.075, 0.03), _black)
			k.at_box(Vector3(0, ny - 0.05, nose - 0.015), Vector3(nw * 0.42, 0.01, 0.015), _chrome)
	k.at_box(Vector3(0, ny + 0.02, nose - 0.03), Vector3(0.045, 0.045, 0.015), _chrome) # a badge
	# Lamps.
	_is(HEAD)
	match m:
		CarDB.FELL, CarDB.KESTREL, CarDB.TERN: # round ones
			for s: float in [-1.0, 1.0]:
				for q: float in ([0.76] if m != CarDB.KESTREL else [0.62, 0.82]):
					k.column(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(s * nw * q, ny, nose + 0.03)), 0.1, 0.09, 0.08, 10, lamp)
		CarDB.SKIFF:
			_pair(Vector3(nw * 0.74, ny + 0.01, _z(0.035)), Vector3(nw * 0.17, 0.035, 0.09), lamp, Vector2(0.9, 0.5))
		CarDB.DRAY, CarDB.AMBULANCE, CarDB.BARROW, CarDB.TILLER:
			_pair(Vector3(nw * 0.78, ny - 0.02, nose + 0.01), Vector3(nw * 0.15, 0.13, 0.05), lamp)
		_:
			_pair(Vector3(nw * 0.72, ny, _z(0.014)), Vector3(nw * 0.2, 0.06, 0.07), lamp, Vector2(0.96, 0.7))
	_is(FIXED)
	_pair(Vector3(nw * 0.93, ny - 0.02, _z(0.03)), Vector3(0.03, 0.05, 0.06), amber)
	_pair(Vector3(nw * 0.66, 0.34, nose - 0.06), Vector3(0.07, 0.035, 0.02), lamp)
	_is(TAIL)
	match m:
		CarDB.DRAY, CarDB.AMBULANCE:
			_pair(Vector3(tw * 0.95, 0.95, tail - 0.0), Vector3(0.05, 0.28, 0.035), red)
		CarDB.BARROW:
			_pair(Vector3(tw * 0.85, 0.72, tail + 0.02), Vector3(0.12, 0.08, 0.03), red)
		CarDB.MORAINE, CarDB.CURLEW, CarDB.PLOVER, CarDB.WREN:
			_pair(Vector3(tw * 0.88, ty + 0.05, _z(0.99)), Vector3(tw * 0.11, 0.14, 0.05), red)
		CarDB.KESTREL:
			for i in 3:
				_pair(Vector3(tw * (0.4 + i * 0.2), ty + 0.02, tail - 0.0), Vector3(tw * 0.075, 0.07, 0.03), red)
		CarDB.SKIFF:
			k.at_box(Vector3(0, ty + 0.03, tail - 0.015), Vector3(tw * 0.88, 0.025, 0.03), red)
			_pair(Vector3(tw * 0.72, ty + 0.0, tail - 0.01), Vector3(tw * 0.16, 0.05, 0.03), red)
		CarDB.FELL, CarDB.TILLER:
			_pair(Vector3(tw * 0.9, ty - 0.02, tail - 0.0), Vector3(0.07, 0.13, 0.03), red)
		_:
			_pair(Vector3(tw * 0.74, ty + 0.02, _z(0.992)), Vector3(tw * 0.2, 0.07, 0.045), red, Vector2(1.0, 0.7))
	_is(FIXED)
	if m not in [CarDB.KESTREL, CarDB.SKIFF, CarDB.BARROW]:
		_pair(Vector3(tw * 0.5, ty + 0.0, tail - 0.012), Vector3(tw * 0.045, 0.05, 0.03), lamp)
	# Plates and pipes.
	k.at_box(Vector3(0, 0.52 if m != CarDB.BARROW else 0.62, tail + 0.05), Vector3(0.23, 0.065, 0.012), MeshKit.hex("d9d3bd"))
	k.at_box(Vector3(0, 0.52 if m != CarDB.BARROW else 0.62, tail + 0.064), Vector3(0.17, 0.028, 0.002), MeshKit.hex("2f4a7a"))
	k.at_box(Vector3(0, 0.39, nose - 0.085), Vector3(0.2, 0.05, 0.01), MeshKit.hex("d9d3bd"))
	for s: float in ([-1.0, 1.0] if m in [CarDB.SKIFF, CarDB.KESTREL, CarDB.REGENT, CarDB.TERN, CarDB.POLICE] else [1.0]):
		k.column(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(s * tw * 0.6, 0.25, tail - 0.12)), 0.035, 0.035, 0.22, 7, _chrome)


## Doors, handles, sills.
func _flanks(m: int) -> void:
	var cab: Array = CABINS[m]
	_is(FIXED)
	var seams: Array[float] = []
	var from := lerpf(cab[0], cab[1], 0.35)
	var to := lerpf(cab[2], cab[3], 0.3)
	var four := CarDB.SEATS[m] == 4
	if m in [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE]:
		seams = [from, lerpf(cab[1], cab[2], 0.24) if m == CarDB.DRAY else cab[2]]
	elif four:
		seams = [from, (from + to) * 0.5, to]
	else:
		seams = [from, lerpf(from, to, 0.82)]
	for t in seams:
		var y := _top(t)
		_pair(Vector3(_wide * _narrow(t) * 0.998, lerpf(0.32, y, 0.5), _z(t)), Vector3(0.006, (y - 0.4) * 0.5, 0.008), _black)
	for i in range(0, seams.size() - 1):
		var t := seams[i + 1] - 0.035
		_pair(Vector3(_wide + 0.006, _top(t) - 0.17, _z(t)), Vector3(0.014, 0.018, 0.075), _dark if m != CarDB.REGENT else _chrome)
	# A line of rubber or chrome below the doors, and one along the shoulder.
	var a := _z(0.5) - CarDB.BASE[m] * 0.5 + WHEEL_R[m] + 0.1
	var b := _z(0.5) + CarDB.BASE[m] * 0.5 - WHEEL_R[m] - 0.1
	_pair(Vector3(_wide * 0.99, 0.27, (a + b) * 0.5), Vector3(0.03, 0.05, (b - a) * 0.5), _dark)
	if m in [CarDB.REGENT, CarDB.KESTREL, CarDB.TERN]:
		_pair(Vector3(_wide * 1.0, 0.36, (a + b) * 0.5), Vector3(0.012, 0.014, (b - a) * 0.5), _chrome)
	if m in [CarDB.MORAINE, CarDB.CURLEW]: # rails on the roof
		_pair(Vector3(_wide * 0.68, _high + 0.05, _z(lerpf(cab[1], cab[2], 0.5))), Vector3(0.018, 0.018, _long * (cab[2] - cab[1]) * 0.42), _dark)
	if m not in [CarDB.BARROW, CarDB.AMBULANCE, CarDB.TERN]:
		k.box(Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(_wide * 0.3, _high + 0.1, _z(cab[2]) - 0.1)), Vector3(0.006, 0.14, 0.006), _black)


## What only one of them has.
func _extras(m: int, plain: bool) -> void:
	var white := Color.WHITE
	match m:
		CarDB.TILLER: # an open bed with something in it
			_is(FIXED)
			var z0 := _z(0.62)
			var z1 := _z(0.985)
			k.at_box(Vector3(0, 1.068, (z0 + z1) * 0.5), Vector3(_wide * 0.8, 0.004, (z1 - z0) * 0.5), _black)
			_is(PAINT)
			_pair(Vector3(_wide * 0.89, 1.13, (z0 + z1) * 0.5), Vector3(_wide * 0.07, 0.09, (z1 - z0) * 0.5), white)
			k.at_box(Vector3(0, 1.13, z1 - 0.02), Vector3(_wide * 0.93, 0.09, 0.05), white)
			if not plain:
				_is(FIXED)
				k.at_box(Vector3(0, 1.21, z0 + 0.22), Vector3(_wide * 0.8, 0.13, 0.2), MeshKit.hex("5b6063"))
				k.at_box(Vector3(0.3, 1.13, z0 + 1.0), Vector3(0.3, 0.07, 0.28), MeshKit.hex("8a6a40"))
				_pair(Vector3(_wide * 0.86, 1.5, z0 - 0.02), Vector3(0.03, 0.3, 0.03), _chrome)
				k.at_box(Vector3(0, 1.8, z0 - 0.02), Vector3(_wide * 0.88, 0.03, 0.03), _chrome)
		CarDB.SKIFF: # a wing
			_is(PAINT)
			k.at_box(Vector3(0, 1.02, _z(0.955)), Vector3(_wide * 0.86, 0.02, 0.14), white)
			_pair(Vector3(_wide * 0.6, 0.93, _z(0.95)), Vector3(0.025, 0.09, 0.06), white)
			if not plain:
				_is(FIXED)
				_pair(Vector3(_wide * 0.97, 0.6, _z(0.72)), Vector3(0.05, 0.1, 0.16), _black, Vector2(1.0, 0.7))
				k.at_box(Vector3(0, 0.24, tail_z()), Vector3(_wide * 0.7, 0.05, 0.1), _black)
		CarDB.KESTREL: # two stripes and a scoop
			_is(FIXED)
			for t: Array in [[0.03, 0.36], [0.89, 0.99]]:
				for i in 4:
					var a := lerpf(t[0], t[1], i / 4.0)
					var b := lerpf(t[0], t[1], (i + 1) / 4.0)
					for s: float in [-0.2, 0.2]:
						k.quad(Vector3(s - 0.11, _top(a) + 0.02, _z(a)), Vector3(s - 0.11, _top(b) + 0.02, _z(b)), Vector3(s + 0.11, _top(b) + 0.02, _z(b)), Vector3(s + 0.11, _top(a) + 0.02, _z(a)), MeshKit.hex("e8e4d8"))
			if not plain:
				_is(PAINT)
				k.at_box(Vector3(0, _top(0.22) + 0.05, _z(0.22)), Vector3(0.2, 0.05, 0.32), white, Vector2(0.8, 0.8))
				k.at_box(Vector3(0, _top(0.97) + 0.05, _z(0.97)), Vector3(_wide * 0.85, 0.025, 0.08), white)
		CarDB.POLICE:
			_bar(0.55, plain)
			_is(FIXED)
			# White doors with a stripe of blue.
			var y := 0.62
			_pair(Vector3(_wide * 1.004, y, _z(0.52)), Vector3(0.004, 0.2, _long * 0.2), MeshKit.hex("eceae2"))
			_pair(Vector3(_wide * 1.01, y - 0.07, _z(0.5)), Vector3(0.004, 0.035, _long * 0.36), MeshKit.hex("1f4fb0"))
			if not plain:
				k.at_box(Vector3(0, 0.55, _z(0.0) - 0.12), Vector3(0.36, 0.2, 0.03), _black)
				_pair(Vector3(0.3, 0.42, _z(0.0) - 0.08), Vector3(0.03, 0.1, 0.06), _black)
		CarDB.AMBULANCE: # a box with everything in it
			_is(FIXED)
			var z0 := _z(0.375)
			var z1 := _z(0.99)
			k.at_box(Vector3(0, (1.1 + _high) * 0.5 - 0.04, (z0 + z1) * 0.5), Vector3(_wide * 1.01, (_high - 1.18) * 0.5, (z1 - z0) * 0.5), MeshKit.hex("eceae2"))
			for y: float in [1.32]:
				_pair(Vector3(_wide * 1.015, y, (z0 + z1) * 0.5), Vector3(0.006, 0.1, (z1 - z0) * 0.5), MeshKit.hex("c43a2e"))
			_pair(Vector3(_wide * 1.002, 0.8, 0), Vector3(0.006, 0.05, _long * 0.36), MeshKit.hex("c43a2e"))
			if not plain:
				_pair(Vector3(_wide * 1.02, 1.85, _z(0.68)), Vector3(0.004, 0.26, 0.085), MeshKit.hex("1f6fb0"))
				_pair(Vector3(_wide * 1.02, 1.85, _z(0.68)), Vector3(0.0045, 0.085, 0.26), MeshKit.hex("1f6fb0"))
				k.at_box(Vector3(0, 1.4, z1 + 0.005), Vector3(0.01, 0.8, 0.006), _black)
				_pair(Vector3(0.45, 1.75, z1 + 0.005), Vector3(0.3, 0.25, 0.006), _glass)
			_bar(0.27, plain)
			_is(SIREN_L)
			k.at_box(Vector3(-_wide * 0.8, _high - 0.12, z1 + 0.02), Vector3(0.12, 0.06, 0.03), MeshKit.hex("b3221e"))
			_is(SIREN_R)
			k.at_box(Vector3(_wide * 0.8, _high - 0.12, z1 + 0.02), Vector3(0.12, 0.06, 0.03), MeshKit.hex("1f4fb0"))
		CarDB.TAXI:
			_is(FIXED)
			k.at_box(Vector3(0, _high + 0.1, _z(0.55)), Vector3(0.36, 0.1, 0.12), MeshKit.hex("f0eee6"))
			for i in 12: # a band of squares
				var t := 0.3 + i * 0.035
				for q in 2:
					_pair(Vector3(_wide * 1.006, 0.6 + q * 0.07, _z(t + (0.0175 if q == 1 else 0.0))), Vector3(0.004, 0.035, _long * 0.00875), _black)
			if not plain:
				k.at_box(Vector3(0, _high + 0.1, _z(0.55) - 0.122), Vector3(0.24, 0.045, 0.004), _black)
		CarDB.BARROW: # the box
			var z0 := _z(0.285)
			var z1 := _z(0.99)
			_is(FIXED)
			k.at_box(Vector3(0, (1.05 + _high) * 0.5, (z0 + z1) * 0.5), Vector3(_wide, (_high - 1.05) * 0.5, (z1 - z0) * 0.5), MeshKit.hex("e4e0d4"))
			_is(PAINT)
			_pair(Vector3(_wide * 1.004, 2.0, (z0 + z1) * 0.5), Vector3(0.006, 0.32, (z1 - z0) * 0.42), white)
			if not plain:
				_is(FIXED)
				for y: float in [1.09, _high - 0.03]:
					_pair(Vector3(_wide * 1.0, y, (z0 + z1) * 0.5), Vector3(0.02, 0.045, (z1 - z0) * 0.5), _chrome)
				for i in 6: # a roller door
					k.at_box(Vector3(0, 1.25 + i * 0.28, z1 + 0.004), Vector3(_wide * 0.86, 0.13, 0.012), MeshKit.hex("c9c4b6"))
				k.at_box(Vector3(0, 0.62, z1 + 0.1), Vector3(_wide * 0.8, 0.05, 0.12), _dark)
		CarDB.TERN: # no roof: seats, a wheel, a screen
			_is(FIXED)
			var ya := _top(0.4)
			var z0 := _z(0.36)
			var z1 := _z(0.72)
			k.at_box(Vector3(0, ya + 0.022, (z0 + z1) * 0.5), Vector3(_wide * 0.78, 0.008, (z1 - z0) * 0.5), _black)
			var hide := MeshKit.hex("b08a5c")
			for s: float in [-0.38, 0.38]:
				k.at_box(Vector3(s, ya + 0.1, _z(0.55)), Vector3(0.24, 0.1, 0.24), hide)
				k.box(Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(s, ya + 0.3, _z(0.62))), Vector3(0.23, 0.26, 0.07), hide, Vector2(0.8, 1.0))
			var a := Vector3(_wide * 0.86, ya - 0.02, _z(0.33))
			var b := Vector3(_wide * 0.74, _high, _z(0.42))
			_is(PAINT)
			for s: float in [-1.0, 1.0]:
				var f := Vector3(s, 1, 1)
				k.quad(a * f + Vector3(-0.03, 0, 0), a * f + Vector3(0.03, 0, 0), b * f + Vector3(0.03, 0, 0), b * f + Vector3(-0.03, 0, 0), white)
				k.quad(a * f + Vector3(0.03, 0, 0.02), a * f + Vector3(-0.03, 0, 0.02), b * f + Vector3(-0.03, 0, 0.02), b * f + Vector3(0.03, 0, 0.02), white)
			k.at_box(b * Vector3(0, 1, 1), Vector3(b.x, 0.025, 0.03), white)
			_is(GLASS)
			k.quad(a, a * FLIP, b * FLIP, b, _glass)
			k.quad(a * FLIP, a, b, b * FLIP, _glass)
			if not plain:
				_is(PAINT)
				_pair(Vector3(_wide + 0.05, ya + 0.12, _z(0.37)), Vector3(0.09, 0.055, 0.045), white)
				_is(FIXED)
				k.column(Transform3D(Basis(Vector3.RIGHT, 1.1), Vector3(-0.38, ya + 0.24, _z(0.45))), 0.17, 0.17, 0.025, 12, _black)
				k.at_box(Vector3(0, ya + 0.08, _z(0.76)), Vector3(_wide * 0.8, 0.07, 0.16), MeshKit.hex("2f2a26"), Vector2(0.95, 0.7))
		CarDB.FELL: # a spare wheel, wide wings, lamps on the roof
			_is(FIXED)
			k.column(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.12, 1.02, _z(1.0))), 0.4, 0.4, 0.22, 12 if not plain else 7, _black)
			if not plain:
				k.column(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.12, 1.02, _z(1.0) + 0.2)), 0.2, 0.18, 0.04, 8, _chrome)
				for i in 4:
					k.at_box(Vector3(-0.45 + i * 0.3, _high + 0.07, _z(0.37)), Vector3(0.1, 0.07, 0.06), _black)
				_is(HEAD)
				for i in 4:
					k.at_box(Vector3(-0.45 + i * 0.3, _high + 0.07, _z(0.37) - 0.065), Vector3(0.08, 0.055, 0.006), MeshKit.hex("efeadb"))
				_is(FIXED)
				k.at_box(Vector3(0, 0.42, _z(0.0) - 0.1), Vector3(_wide * 0.5, 0.07, 0.07), _dark)


func tail_z() -> float:
	return _z(1.0)


## Blue and red lamps across the roof.
func _bar(t: float, plain: bool) -> void:
	var y := (_high if t > 0.4 else 2.1) + 0.0
	_is(FIXED)
	k.at_box(Vector3(0, y + 0.035, _z(t)), Vector3(_wide * 0.66, 0.035, 0.13), _black)
	_is(SIREN_L)
	k.at_box(Vector3(-_wide * 0.38, y + 0.11, _z(t)), Vector3(_wide * 0.26, 0.055, 0.12), MeshKit.hex("b3221e"), Vector2(0.94, 0.8))
	_is(SIREN_R)
	k.at_box(Vector3(_wide * 0.38, y + 0.11, _z(t)), Vector3(_wide * 0.26, 0.055, 0.12), MeshKit.hex("1f4fb0"), Vector2(0.94, 0.8))
	if not plain:
		_is(FIXED)
		k.at_box(Vector3(0, y + 0.1, _z(t)), Vector3(_wide * 0.1, 0.045, 0.1), MeshKit.hex("d9d6cc"))


func _wheels(m: int, plain: bool) -> void:
	var r := WHEEL_R[m]
	var tyre := MeshKit.hex("101213")
	var rim := MeshKit.hex("a9aeb1") if m not in [CarDB.FELL, CarDB.POLICE, CarDB.DRAY] else MeshKit.hex("4b5053")
	for s: float in [-1.0, 1.0]:
		for f: float in [-1.0, 1.0]:
			var z := f * CarDB.BASE[m] * 0.5
			var out := Basis(Vector3.BACK, -s * PI * 0.5) # a column's up is now outward
			_is(FIXED)
			k.tag = Vector2.ZERO
			# The arch: dark, and round it a lip that stands out a little.
			var x := s * _wide * _narrow(z / _long + 0.5)
			k.column(Transform3D(out, Vector3(x - s * 0.12, r + 0.02, z)), r + 0.07, r + 0.07, 0.126, 14 if not plain else 8, _black)
			if not plain:
				var plastic := m in [CarDB.FELL, CarDB.MORAINE, CarDB.TILLER, CarDB.DRAY]
				_is(FIXED if plastic else PAINT)
				var wide := 0.075 if plastic else 0.035
				var lift := 0.05 if plastic else 0.018
				for i in 12:
					var a := -0.12 + (PI + 0.24) * i / 12.0
					var b := -0.12 + (PI + 0.24) * (i + 1) / 12.0
					var r0 := r + 0.055
					var r1 := r0 + wide
					var pa := Vector3(x + s * lift, r + 0.02 + sin(a) * r0, z + cos(a) * r0)
					var pb := Vector3(x + s * lift, r + 0.02 + sin(b) * r0, z + cos(b) * r0)
					var qa := Vector3(x, r + 0.02 + sin(a) * r1, z + cos(a) * r1)
					var qb := Vector3(x, r + 0.02 + sin(b) * r1, z + cos(b) * r1)
					var col := _dark if plastic else Color.WHITE
					if s > 0.0:
						k.quad(pa, qa, qb, pb, col)
					else:
						k.quad(qa, pa, pb, qb, col)
			k.tag1 = Vector2(WHEEL, _wide - 0.1)
			k.tag = Vector2(z, r)
			var axle := Vector3(s * (_wide - 0.1), r, z)
			if plain:
				k.column(Transform3D(out, axle - Vector3(s * 0.1, 0, 0)), r, r, 0.21, 8, tyre)
				k.column(Transform3D(out, axle + Vector3(s * 0.1, 0, 0)), r * 0.6, r * 0.55, 0.02, 6, rim)
				continue
			k.column(Transform3D(out, axle - Vector3(s * 0.13, 0, 0)), r * 0.96, r, 0.03, 16, tyre, false)
			var inside := Transform3D(Basis(Vector3.BACK, s * PI * 0.5), axle - Vector3(s * 0.13, 0, 0))
			for i in 16: # seen when it lies on its roof
				k.tri(inside.origin, inside * (Vector3(cos(TAU * i / 16.0), 0, -sin(TAU * i / 16.0)) * r * 0.96), inside * (Vector3(cos(TAU * (i + 1) / 16.0), 0, -sin(TAU * (i + 1) / 16.0)) * r * 0.96), _black)
			k.column(Transform3D(out, axle - Vector3(s * 0.1, 0, 0)), r, r, 0.17, 16, tyre, false)
			k.column(Transform3D(out, axle + Vector3(s * 0.07, 0, 0)), r, r * 0.93, 0.035, 16, tyre)
			k.column(Transform3D(out, axle + Vector3(s * 0.104, 0, 0)), r * 0.7, r * 0.68, 0.006, 14, rim.darkened(0.75))
			for i in SPOKES[m]:
				var a := TAU * i / SPOKES[m]
				var b := Basis(Vector3.RIGHT, a)
				k.box(Transform3D(b, axle + Vector3(s * 0.112, 0, 0) + b * Vector3(0, r * 0.36, 0)), Vector3(0.012, r * 0.32, r * (0.3 / SPOKES[m] + 0.02)), rim)
			for i in 14: # the edge of the rim
				var a := TAU * i / 14.0
				var b := TAU * (i + 1) / 14.0
				var u := Vector3(0, cos(a), sin(a)) * r
				var v := Vector3(0, cos(b), sin(b)) * r
				var at := axle + Vector3(s * 0.12, 0, 0)
				if s > 0.0:
					k.quad(at + u * 0.62, at + u * 0.72, at + v * 0.72, at + v * 0.62, rim)
				else:
					k.quad(at + u * 0.72, at + u * 0.62, at + v * 0.62, at + v * 0.72, rim)
			k.column(Transform3D(out, axle + Vector3(s * 0.11, 0, 0)), r * 0.16, r * 0.1, 0.025, 8, rim)
	k.tag = Vector2.ZERO
