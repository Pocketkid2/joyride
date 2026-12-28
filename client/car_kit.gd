class_name CarKit
extends RefCounted
## The sixteen cars, each in two shapes: one for near by, with doors, lamps, mirrors
## and spokes, windows one can see through and somebody at the wheel, and a plain one
## for further off.
##
## A body is given as its side view: height over length, nose first, 0 the front bumper
## and 1 the back. Where the cabin and its windows are is in CarGlass.

## What a face belongs to. FOLK are the people in it: which seat is the second number.
enum { FIXED, PAINT, GLASS, HEAD, TAIL, WHEEL, SIREN_L, SIREN_R, FOLK }

const FAR_FROM := 55.0 ## metres from which the plain shape will do

const BODIES: Array[Array] = [
	[[0.0, 0.5], [0.012, 0.68], [0.05, 0.79], [0.13, 0.875], [0.255, 0.935], [0.6, 0.935], [0.9, 0.96], [0.985, 0.93], [1.0, 0.58]], # Plover
	[[0.0, 0.5], [0.012, 0.68], [0.045, 0.79], [0.13, 0.88], [0.268, 0.94], [0.55, 0.935], [0.78, 0.975], [0.9, 1.0], [0.975, 0.98], [0.99, 0.86], [1.0, 0.56]], # Heron
	[[0.0, 0.55], [0.008, 0.84], [0.03, 0.97], [0.09, 1.07], [0.15, 1.12], [0.5, 1.13], [0.994, 1.13], [1.0, 0.9]], # Dray
	[[0.0, 0.4], [0.02, 0.54], [0.1, 0.67], [0.25, 0.83], [0.55, 0.845], [0.8, 0.93], [0.96, 0.93], [0.99, 0.8], [1.0, 0.48]], # Skiff
	[[0.0, 0.66], [0.01, 0.98], [0.035, 1.09], [0.12, 1.16], [0.264, 1.2], [0.6, 1.2], [0.985, 1.2], [1.0, 0.66]], # Tiller
	[[0.0, 0.52], [0.01, 0.75], [0.03, 0.83], [0.12, 0.9], [0.265, 0.95], [0.55, 0.945], [0.8, 0.985], [0.9, 1.01], [0.975, 0.99], [0.992, 0.86], [1.0, 0.56]], # Police car
	[[0.0, 0.62], [0.01, 0.93], [0.045, 1.03], [0.14, 1.1], [0.255, 1.13], [0.6, 1.12], [0.95, 1.14], [0.988, 1.05], [1.0, 0.66]], # Moraine
	[[0.0, 0.5], [0.012, 0.7], [0.05, 0.8], [0.13, 0.88], [0.275, 0.94], [0.6, 0.94], [0.9, 0.98], [0.985, 0.94], [1.0, 0.58]], # Curlew
	[[0.0, 0.54], [0.01, 0.79], [0.07, 0.86], [0.34, 0.95], [0.6, 0.945], [0.8, 0.99], [0.96, 0.98], [0.99, 0.86], [1.0, 0.58]], # Kestrel
	[[0.0, 0.52], [0.02, 0.72], [0.06, 0.82], [0.14, 0.92], [0.235, 0.965], [0.6, 0.955], [0.93, 0.965], [0.985, 0.9], [1.0, 0.58]], # Wren
	[[0.0, 0.5], [0.012, 0.7], [0.045, 0.78], [0.15, 0.855], [0.295, 0.91], [0.55, 0.9], [0.8, 0.945], [0.95, 0.94], [0.99, 0.82], [1.0, 0.54]], # Taxi
	[[0.0, 0.6], [0.004, 1.0], [0.012, 1.28], [0.03, 1.36], [0.254, 1.36], [0.262, 1.24]], # Barrow: only its cab
	[[0.0, 0.62], [0.01, 0.98], [0.045, 1.13], [0.14, 1.23], [0.3, 1.23], [0.98, 1.2], [1.0, 0.65]], # Ambulance
	[[0.0, 0.46], [0.015, 0.66], [0.06, 0.75], [0.15, 0.82], [0.335, 0.885], [0.6, 0.88], [0.8, 0.925], [0.95, 0.915], [0.99, 0.8], [1.0, 0.5]], # Tern
	[[0.0, 0.68], [0.012, 1.02], [0.05, 1.09], [0.28, 1.15], [0.6, 1.15], [0.97, 1.15], [1.0, 0.68]], # Fell
	[[0.0, 0.52], [0.01, 0.8], [0.05, 0.86], [0.15, 0.915], [0.29, 0.96], [0.6, 0.95], [0.82, 0.995], [0.93, 1.0], [0.985, 0.94], [1.0, 0.58]], # Regent
]
const WHEEL_R: Array[float] = [0.32, 0.335, 0.35, 0.345, 0.4, 0.35, 0.385, 0.335, 0.355, 0.295, 0.345, 0.43, 0.39, 0.33, 0.41, 0.365]
## How high the underside is, and the middle of the bumpers.
const LOW: Array[float] = [0.2, 0.19, 0.28, 0.15, 0.4, 0.2, 0.3, 0.2, 0.2, 0.2, 0.2, 0.42, 0.38, 0.17, 0.44, 0.18]
const BUMP: Array[float] = [0.42, 0.42, 0.5, 0.36, 0.62, 0.43, 0.54, 0.42, 0.44, 0.42, 0.44, 0.62, 0.6, 0.4, 0.62, 0.42]
const SPOKES: Array[int] = [5, 10, 6, 5, 6, 8, 5, 7, 5, 4, 8, 6, 6, 9, 6, 12]

static var _near: Array[ArrayMesh] = []
static var _manned: Array[ArrayMesh] = [] ## the same with people on all seats
static var _far: Array[ArrayMesh] = []
static var _armored: Array[ArrayMesh] = [] ## the truck that carries money: near by, with people in it, and from afar
static var _lamp_places := PackedVector3Array()
static var _toys: Array[Array] = [] ## for each model: corners, normals, colours, parts, triangles


static func forget() -> void:
	_near.clear()
	_manned.clear()
	_armored.clear()
	_far.clear()


## Most cars near by stand parked, so those that somebody sits in have a mesh of their own.
static func near(m: int, manned := false) -> ArrayMesh:
	if _near.is_empty():
		for n in CarDB.COUNT:
			var kit := CarKit.new()
			kit._build(n, false)
			var panes := kit.g.arrays()
			panes[Mesh.ARRAY_CUSTOM0] = kit._hung
			for people: bool in [false, true]:
				if people:
					for seat in CarDB.SEATS[n]:
						kit._passenger(seat, n)
				var mesh := MeshKit.to_mesh(kit.k.arrays(), Looks.material("car"))
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, panes, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
				mesh.surface_set_material(1, Looks.material("glass"))
				(_manned if people else _near).append(mesh)
	return _manned[m] if manned else _near[m]


## The truck that goes from store to store for the money.
static func armored(from_afar: bool, manned: bool) -> ArrayMesh:
	if _armored.is_empty():
		var kit := CarKit.new()
		kit._plated = true
		kit._build(CarDB.BARROW, false)
		var panes := kit.g.arrays()
		panes[Mesh.ARRAY_CUSTOM0] = kit._hung
		for people: bool in [false, true]:
			if people:
				for seat in 2:
					kit._passenger(seat, CarDB.BARROW)
			var mesh := MeshKit.to_mesh(kit.k.arrays(), Looks.material("car"))
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, panes, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
			mesh.surface_set_material(1, Looks.material("glass"))
			_armored.append(mesh)
		kit = CarKit.new()
		kit._plated = true
		_armored.append(MeshKit.to_mesh(kit._build(CarDB.BARROW, true), Looks.material("car")))
	return _armored[2 if from_afar else int(manned)]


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
		_lamp_places.append(Vector3(kit._wide * 0.7, kit._lamp_y(n), kit._z(0.0) - 0.06))
		_lamp_places.append(Vector3(kit._wide * 0.74, kit._top(0.985) - 0.14 if n != CarDB.BARROW else 0.78, kit._z(1.0) + 0.05))
	_toys = all


func _toy(m: int) -> void:
	_long = CarDB.HALF_LONG[m] * 2.0
	_wide = CarDB.HALF_WIDE[m]
	_high = CarDB.HIGH[m]
	_body = BODIES[m]
	_low = LOW[m]
	_is(PAINT)
	var rows: Array[PackedVector3Array] = []
	for t: float in ([0.0, 0.03, 0.3, 0.92, 1.0] if m != CarDB.BARROW else [0.0, 0.012, 0.03, 0.254, 0.262]):
		var y := _top(t)
		var w := _wide * _narrow(t)
		rows.append(PackedVector3Array([Vector3(w, _low + 0.06, _z(t)), Vector3(w, y - 0.06, _z(t)), Vector3(w * 0.9, y, _z(t)), Vector3(-w * 0.9, y, _z(t)), Vector3(-w, y - 0.06, _z(t)), Vector3(-w, _low + 0.06, _z(t))]))
	_loft(rows, Color.WHITE)
	k.quad(rows[0][5], rows[0][4], rows[0][1], rows[0][0], Color.WHITE)
	k.quad(rows[4][0], rows[4][1], rows[4][4], rows[4][5], Color.WHITE)
	if m != CarDB.TERN:
		var cab: Array = CarGlass.CABINS[m]
		var up := _wide * CarGlass.ROOF_WIDE[m]
		var roof := CarGlass.roof_of(m)
		var lo := _wide * 0.93
		var p: Array[Vector3] = [Vector3(lo, _top(cab[0]) - 0.02, _z(cab[0])), Vector3(up, roof, _z(cab[1])), Vector3(up, roof, _z(cab[2])), Vector3(lo, _top(cab[3]) - 0.02, _z(cab[3]))]
		k.quad(p[2] * FLIP, p[2], p[1], p[1] * FLIP, Color.WHITE)
		_is(GLASS)
		k.quad(p[1] * FLIP, p[1], p[0], p[0] * FLIP, _glass)
		k.quad(p[3] * FLIP, p[3], p[2], p[2] * FLIP, _glass)
		k.quad(p[3], p[0], p[1], p[2], _glass)
		k.quad(p[0] * FLIP, p[3] * FLIP, p[2] * FLIP, p[1] * FLIP, _glass)
	if m == CarDB.BARROW:
		_is(FIXED)
		k.at_box(Vector3(0, 0.8, _z(0.62)), Vector3(0.5, 0.25, _long * 0.36), _black)
	if m == CarDB.BARROW or m == CarDB.AMBULANCE:
		_is(FIXED)
		k.at_box(Vector3(0, (1.05 + _high) * 0.5, _z(0.64)), Vector3(_wide, (_high - 1.05) * 0.5, _long * 0.35), MeshKit.hex("e4e0d4"))
	_is(FIXED)
	for s: float in [-1.0, 1.0]:
		for f: float in [-1.0, 1.0]:
			k.at_box(Vector3(s * (_wide - 0.1), WHEEL_R[m], f * CarDB.BASE[m] * 0.5), Vector3(0.12, WHEEL_R[m], WHEEL_R[m] * 0.9), _black, Vector2(1.0, 0.6))


var k := MeshKit.new()
var g := MeshKit.new() ## the windows of the near shape
var _plated := false ## a Barrow made of steel
var _long := 0.0
var _wide := 0.0
var _high := 0.0
var _body: Array = []
var _low := 0.0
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


## The middle of the headlamps: those of a truck with a flat face are down by its bumper.
func _lamp_y(m: int) -> float:
	return 0.8 if m == CarDB.BARROW else _top(0.025) - 0.13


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
	_low = LOW[m]
	_which = m
	_shell(m, plain)
	if m != CarDB.TERN:
		_cabin(m, plain)
	if not plain:
		_inside(m)
	if plain:
		_plain_lights()
	else:
		_face(m)
		_flanks(m)
	_extras(m, plain)
	if not plain:
		_doors(m)
	_wheels(m, plain)
	return k.arrays()


## How far the wheel wells reach round a wheel, and how deep they go into the car: the
## front ones as deep as a wheel that is turned all the way needs.
const BED := Vector2(0.6, 0.975) ## where the bed of the pickup is open, as shares of its length
const WELL := 0.075
const DEEP := 0.46

func _well(z: float, m: int) -> float:
	for f: float in [-1.0, 1.0]:
		var off := z - f * CarDB.BASE[m] * 0.5
		var r := WHEEL_R[m] + WELL
		if absf(off) <= r + 0.0001:
			return WHEEL_R[m] + 0.02 + sqrt(maxf(r * r - off * off, 0.0))
	return -1.0


## The body: rings across it, one behind the other, with round shoulders. Near by it is
## open over the wheels and under the cabin.
func _shell(m: int, plain: bool) -> void:
	_is(PAINT)
	var square := m in [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE, CarDB.FELL, CarDB.TILLER]
	var stops: Array[Vector2] = [] # where, and whether it is cut for a wheel there
	for p: Array in _body:
		stops.append(Vector2(p[0], 0))
	var cab: Array = CarGlass.CABINS[m]
	var hole := Vector2(cab[0], cab[3]) if m != CarDB.TERN else Vector2(0.335, 0.74)
	if not plain: # a few more, so that the curves are round
		var more: Array[float] = [0.06, 0.18, 0.4, 0.7, 0.9, hole.x, hole.y]
		if m == CarDB.TILLER:
			more.append_array([BED.x, BED.y])
		for t in more:
			if t <= _body[-1][0]:
				stops.append(Vector2(t, 0))
		var r := WHEEL_R[m] + WELL
		for f: float in [-1.0, 1.0]:
			var mid := 0.5 + f * CarDB.BASE[m] * 0.5 / _long
			if m == CarDB.BARROW and f > 0.0: # there is only a frame between those
				continue
			for i in range(stops.size() - 1, -1, -1): # its own ones will do there
				if absf(stops[i].x - mid) < r / _long + 0.004 and stops[i].x != hole.x and stops[i].x != hole.y and stops[i].x != BED.y:
					stops.remove_at(i)
			for i in range(stops.size()):
				if absf(stops[i].x - mid) < r / _long:
					stops[i].y = 1
			stops.append(Vector2(mid - r / _long, 0))
			stops.append(Vector2(mid + r / _long, 2))
			for i in 11:
				stops.append(Vector2(mid - cos(PI * i / 10.0) * r / _long, 1))
		stops.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x if absf(a.x - b.x) > 0.00001 else a.y < b.y)
	var rows: Array[PackedVector3Array] = []
	var open := PackedByteArray()
	for stop in stops:
		var t := stop.x
		var y := _top(t)
		var w := _wide * _narrow(t)
		var z := _z(t)
		var row := PackedVector3Array()
		var half: Array[Vector2]
		if plain:
			half = [Vector2(0.95, _low + 0.05), Vector2(1.0, lerpf(_low, y, 0.55)), Vector2(0.9 if not square else 0.95, y)]
		elif square:
			half = [Vector2(0.94, _low), Vector2(0.99, _low + 0.15), Vector2(1.0, lerpf(_low + 0.15, y, 0.6)), Vector2(0.985, y - 0.07), Vector2(0.95, y - 0.012), Vector2(0.6, y)]
		else:
			half = [Vector2(0.93, _low + 0.02), Vector2(0.985, _low + 0.16), Vector2(1.0, lerpf(_low + 0.16, y, 0.5)), Vector2(0.985, lerpf(_low + 0.16, y, 0.78)), Vector2(0.94, y - 0.045), Vector2(0.86, y - 0.008), Vector2(0.5, y + 0.012)]
		if stop.y == 1.0:
			_cut_well(half, _well(z, m))
		for q in half:
			row.append(Vector3(q.x * w, q.y, z))
		for i in range(half.size() - 1, -1, -1):
			row.append(Vector3(-half[i].x * w, half[i].y, z))
		rows.append(row)
		var inside := t > hole.x - 0.0001 and t < hole.y - 0.0001
		open.append(int(not plain and (inside or m == CarDB.TILLER and t > BED.x - 0.0001 and t < BED.y - 0.0001)))
	_loft(rows, Color.WHITE, open)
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
	if m == CarDB.BARROW: # the frame its box stands on
		k.at_box(Vector3(0, 0.82, _z(0.62)), Vector3(0.46, 0.16, _long * 0.37), _black)
	if plain:
		k.at_box(Vector3(0, _low + 0.04, 0), Vector3(_wide * 0.88, 0.06, _long * 0.47), _black)
		return
	var r := WHEEL_R[m] + WELL
	var half_base := CarDB.BASE[m] * 0.5
	k.at_box(Vector3(0, _low + 0.03, 0), Vector3(_wide - 0.46, 0.06, _long * 0.47), _black)
	for z: Vector2 in [Vector2(-_long * 0.47, -half_base - r), Vector2(-half_base + r, half_base - r), Vector2(half_base + r, _long * 0.47)]:
		if z.y > z.x:
			_pair(Vector3(_wide * 0.88 - 0.21, _low + 0.03, (z.x + z.y) * 0.5), Vector3(0.21, 0.06, (z.y - z.x) * 0.5), _black)


## Takes away what is lower than the wheel well. Where that is higher than the car is
## there, the wing rises over the wheel.
func _cut_well(half: Array[Vector2], y: float) -> void:
	var n := half.size()
	var x := half[0].x
	for i in n - 1:
		if half[i].y <= y and half[i + 1].y > y:
			x = lerpf(half[i].x, half[i + 1].x, (y - half[i].y) / (half[i + 1].y - half[i].y))
	for i in n:
		var least := y + maxf(i - (n - 5), 0) * 0.018
		if i < n - 1 and half[i].y < least:
			half[i] = Vector2(maxf(x, 0.985) if half[n - 1].y < y + 0.05 and i < n - 3 else (x if i < n - 3 else half[i].x), least)


## A skin over rings of points, from the front to the back, seen from outside; every
## corner's light is that of the curve through it.
## Where `open` is set, the middle of a ring and of the next one stay apart.
func _loft(rows: Array[PackedVector3Array], col: Color, open := PackedByteArray()) -> void:
	var n := rows[0].size()
	var from := k.v.size()
	for j in rows.size():
		for i in n:
			var across := rows[j][mini(i + 1, n - 1)] - rows[j][maxi(i - 1, 0)]
			var along := rows[mini(j + 1, rows.size() - 1)][i] - rows[maxi(j - 1, 0)][i]
			k.v.append(rows[j][i])
			var nrm := across.cross(along)
			k.n.append(nrm.normalized() if nrm.length_squared() > 1e-8 else Vector3(1.0 if i < n / 2 else -1.0, 0, 0))
			k.c.append(col)
			k.uv.append(k.tag1)
			k.uv2.append(k.tag)
	for j in rows.size() - 1:
		for i in n - 1:
			if not open.is_empty() and open[j] == 1 and absi(i - n / 2 + 1) < 2:
				continue
			var a := from + j * n + i
			k.idx.append_array(PackedInt32Array([a, a + n, a + 1, a + 1, a + n, a + n + 1]))


## The cabin: near by a frame of posts with windows in it, further off a closed box with
## dark panes on it.
func _cabin(m: int, plain: bool) -> void:
	var cab: Array = CarGlass.CABINS[m]
	var roof := CarGlass.roof_of(m)
	var ya := _top(cab[0]) - 0.02
	var white := Color.WHITE
	var p := CarGlass.corners(m)
	var up := p[1].x
	_is(PAINT)
	# The roof is a little round.
	var rows: Array[PackedVector3Array] = []
	for q: Array in ([[cab[1], 0.0], [lerpf(cab[1], cab[2], 0.12), 0.045], [lerpf(cab[1], cab[2], 0.5), 0.06], [lerpf(cab[1], cab[2], 0.88), 0.045], [cab[2], 0.0]] if not plain else [[cab[1], 0.0], [cab[2], 0.0]]):
		var y: float = roof - 0.05 + q[1]
		rows.append(PackedVector3Array([Vector3(up, roof - 0.05, _z(q[0])), Vector3(up * 0.9, y + 0.0, _z(q[0])), Vector3(-up * 0.9, y + 0.0, _z(q[0])), Vector3(-up, roof - 0.05, _z(q[0]))]))
	_loft(rows, white)
	var front: Array[Vector3] = [p[0], p[0] * FLIP, p[1] * FLIP, p[1]]
	var back: Array[Vector3] = [p[3] * FLIP, p[3], p[2], p[2] * FLIP]
	var right: Array[Vector3] = [p[3], p[0], p[1], p[2]]
	var left: Array[Vector3] = [p[0] * FLIP, p[3] * FLIP, p[2] * FLIP, p[1] * FLIP]
	var panes := CarGlass.panes(m)
	if plain:
		for face: Array[Vector3] in [front, back, right, left]:
			k.quad(face[0], face[1], face[2], face[3], white)
		_is(GLASS)
		for q: PackedVector3Array in panes:
			if not q.is_empty():
				var out := (q[1] - q[0]).cross(q[2] - q[0]).normalized() * 0.012
				k.quad(q[0] + out, q[1] + out, q[2] + out, q[3] + out, _glass)
	else:
		_frame(front, [panes[0]])
		_frame(back, [panes[1]])
		var on_right := []
		var on_left := []
		for i in range(2, CarGlass.MOST, 2):
			on_right.push_front(panes[i])
			on_left.append(panes[i + 1])
		_frame(right, on_right)
		_frame(left, on_left)
		for i in CarGlass.MOST:
			_glaze(panes[i], i)
		# What is over the heads of those inside.
		_is(FIXED)
		k.quad(p[1] * FLIP - Vector3(0, 0.012, 0), p[1] - Vector3(0, 0.012, 0), p[2] - Vector3(0, 0.012, 0), p[2] * FLIP - Vector3(0, 0.012, 0), MeshKit.hex("8d8a82"))
	if plain:
		return
	_is(FIXED)
	# Wipers, at rest: flat along the foot of the windscreen.
	var foot := p[0].lerp(p[1], 0.05) + Vector3(0, 0.02, -0.02)
	var thick := (p[1] - p[0]).normalized() * 0.016
	thick.x = 0.0
	for s: float in [-0.72, 0.04]:
		var q0 := Vector3(s * _wide, foot.y, foot.z)
		var q1 := Vector3((s + 0.66) * _wide, foot.y, foot.z)
		k.quad(q1 - thick, q0 - thick, q0 + thick, q1 + thick, _black)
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


## A side of the cabin with its windows, given from left to right, left open. Dark from
## the inside.
func _frame(p: Array[Vector3], holes: Array) -> void:
	var lining := MeshKit.hex("3a3b3b")
	var both := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		_is(PAINT)
		k.quad(a, b, c, d, Color.WHITE)
		_is(FIXED)
		k.quad(b, a, d, c, lining)
	var low := p[0]
	var high := p[3]
	for h: PackedVector3Array in holes:
		if h.is_empty():
			continue
		# The post before it, and what is below and above it.
		var a0 := _meet(h[3], h[0], p[0], p[1])
		var a1 := _meet(h[0], h[3], p[3], p[2])
		var b0 := _meet(h[2], h[1], p[0], p[1])
		var b1 := _meet(h[1], h[2], p[3], p[2])
		both.call(low, a0, a1, high)
		both.call(a0, b0, h[1], h[0])
		both.call(h[3], h[2], b1, a1)
		low = b0
		high = b1
	both.call(low, p[1], p[2], high)


## Where the line through two corners of a window, made longer, meets an edge of the side.
static func _meet(from: Vector3, to: Vector3, a: Vector3, b: Vector3) -> Vector3:
	return Geometry3D.get_closest_points_between_segments(from, to + (to - from), a, b)[1]


## The glass of a window: UV goes across it in metres, from its middle, UV2 says which
## one it is and how large.
func _glaze(p: PackedVector3Array, number: int) -> void:
	if p.is_empty():
		return
	var w := (p[1] - p[0]).length() * 0.5
	var h := (p[3] - p[0]).length() * 0.5
	g.tag = Vector2(number, h * 0.25 + floorf(w * 100.0))
	g.quad(p[0], p[1], p[2], p[3], Color.WHITE, Vector2(-w, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h))


## What one sees through the windows: seats, a dashboard and whoever sits there.
func _inside(m: int) -> void:
	var cab: Array = CarGlass.CABINS[m]
	var open := m == CarDB.TERN
	var roof := CarGlass.roof_of(m) if not open else 1.42
	var z0 := _z(cab[0] if not open else 0.335)
	var z1 := _z(cab[3] if not open else 0.74)
	var belt := _top(cab[0] if not open else 0.4)
	var hip := hip_of(m)
	var ground := floor_of(m)
	var w := _wide * 0.86
	var cloth: Color = [MeshKit.hex("4a4b4d"), MeshKit.hex("6f655a"), MeshKit.hex("2c2d30"), MeshKit.hex("7d6248")][(m * 7) % 4] if not open else MeshKit.hex("b08a5c")
	var lining := MeshKit.hex("2b2c2d")
	_is(FIXED)
	# The floor, and the insides of the doors. The body is a little higher in the middle.
	k.quad(Vector3(-w, ground, z1), Vector3(w, ground, z1), Vector3(w, ground, z0), Vector3(-w, ground, z0), _dark)
	for s: float in [-1.0, 1.0]:
		var a := Vector3(s * w, ground, z0)
		var b := Vector3(s * w, ground, z1)
		var c := Vector3(s * w, _top(z1 / _long + 0.5), z1)
		var d := Vector3(s * w, belt, z0)
		if s > 0.0:
			k.quad(a, b, c, d, lining)
		else:
			k.quad(b, a, d, c, lining)
	var yb := _top(z1 / _long + 0.5)
	k.quad(Vector3(w, ground, z1), Vector3(-w, ground, z1), Vector3(-w, yb, z1), Vector3(w, yb, z1), lining)
	k.quad(Vector3(-w, ground, z0), Vector3(w, ground, z0), Vector3(w, belt, z0), Vector3(-w, belt, z0), lining)
	var rows := PackedFloat32Array([seat_z(m, 0)])
	if CarDB.SEATS[m] == 4:
		rows.append(seat_z(m, 2))
		if m in [CarDB.HERON, CarDB.POLICE, CarDB.TAXI, CarDB.REGENT]: # the shelf under the rear window
			k.quad(Vector3(-w, yb + 0.005, z1), Vector3(w, yb + 0.005, z1), Vector3(w, yb - 0.01, rows[1] + 0.42), Vector3(-w, yb - 0.01, rows[1] + 0.42), lining)
	elif m in CarGlass.TRUCKS:
		var wall := minf(rows[0] + 0.5, z1 - 0.01)
		k.quad(Vector3(-w, ground, wall), Vector3(w, ground, wall), Vector3(w, roof - 0.06, wall), Vector3(-w, roof - 0.06, wall), lining)
	# The dashboard and the wheel.
	var dash := rows[0] - 0.62
	k.at_box(Vector3(0, belt - 0.1, (z0 + dash) * 0.5), Vector3(w, 0.12, absf(dash - z0) * 0.5), _dark)
	var x := _wide * 0.42
	k.column(Transform3D(Basis(Vector3.RIGHT, 1.15), Vector3(-x, wheel_of(m), dash + 0.12)), 0.18, 0.18, 0.025, 12, _black)
	for i in rows.size():
		for s: float in [-1.0, 1.0]:
			_is(FIXED)
			var at := Vector3(s * x, hip, rows[i])
			var under := maxf(hip - 0.21, 0.2) # not through the floor of a low one
			k.at_box(Vector3(at.x, (hip - 0.03 + under) * 0.5, at.z - 0.06), Vector3(_wide * 0.25, (hip - 0.03 - under) * 0.5, 0.26), cloth)
			k.box(Transform3D(Basis(Vector3.RIGHT, 0.2), at + Vector3(0, 0.24, 0.25)), Vector3(_wide * 0.24, 0.32, 0.06), cloth, Vector2(0.85, 1.0))
			if hip + 0.75 < roof:
				k.at_box(at + Vector3(0, 0.65, 0.33), Vector3(0.12, 0.08, 0.045), cloth)


## Where the gaps before, between and behind the doors are, as shares of its length.
static func seams_of(m: int) -> Array[float]:
	var out: Array[float] = []
	for z: float in CarGlass.DOORS[m]:
		out.append(z / (CarDB.HALF_LONG[m] * 2.0) + 0.5)
	return out


## Between where and where the door for a seat is, from the middle of the car: x is its
## hinge, y the end with the handle.
static func door_of(m: int, seat: int) -> Vector2:
	var seams: Array = CarGlass.DOORS[m]
	var k_ := 1 if seat >= 2 and seams.size() > 2 else 0
	return Vector2(seams[k_], seams[k_ + 1])


## How high the lower edge of a door is.
static func sill_of(m: int) -> float:
	return LOW[m] + 0.1


## Cuts the doors out of the sides: whatever lies there gets the number of its door as
## the second of its first pair, and the hinge as its second pair, and the shader turns it
## about that. Behind it one sees into the car, and both it and the hole have edges.
func _doors(m: int) -> void:
	_which = m
	var sill := sill_of(m)
	var seams := seams_of(m)
	var panes := CarGlass.panes(m)
	var turns := PackedFloat32Array()
	turns.resize(g.v.size() * 3)
	var old := k.idx
	k.idx = PackedInt32Array()
	var sides: Array = [[], []] # the triangles of either side that may be cut
	for i in range(0, old.size(), 3):
		var a := k.v[old[i]]
		var b := k.v[old[i + 1]]
		var c := k.v[old[i + 2]]
		var least := _wide * 0.72
		var part := k.uv[old[i]].x
		if part != FOLK and (a.x > least and b.x > least and c.x > least or a.x < -least and b.x < -least and c.x < -least) and maxf(a.y, maxf(b.y, c.y)) > sill:
			(sides[1 if a.x > 0.0 else 0] as Array).append(PackedInt32Array([old[i], old[i + 1], old[i + 2]]))
		else:
			k.idx.append_array(PackedInt32Array([old[i], old[i + 1], old[i + 2]]))
	for s in 2:
		var left: Array = sides[s]
		for d in seams.size() - 1:
			var z0 := _z(seams[d])
			var z1 := _z(seams[d + 1])
			var belt := maxf(_top(seams[d]), _top(seams[d + 1]))
			var number := d * 2 + s + 1
			var hinge := Vector2((_wide if s == 1 else -_wide) * 0.97, z0)
			# What it covers, looked at from the side: a box, and the frame of its window above.
			var fields: Array[PackedVector2Array] = [PackedVector2Array([Vector2(z0, sill), Vector2(z1, sill), Vector2(z1, belt), Vector2(z0, belt)])]
			for i in range(3 - s, CarGlass.MOST, 2): # the windows on the right have even numbers
				var pane: PackedVector3Array = panes[i]
				if pane.is_empty():
					continue
				var mid := (pane[0] + pane[2]) * 0.5
				if mid.z < z0 or mid.z > z1:
					continue
				var frame := PackedVector2Array()
				for c in pane.size():
					var q := pane[c]
					var z := q.z + signf(q.z - mid.z) * 0.035
					if q.y > mid.y:
						frame.append(Vector2(z, q.y + 0.035))
						continue
					# Below the window it is as wide as the door, not as the window.
					var foot: Array[Vector2] = [Vector2(z, q.y - 0.025), Vector2(clampf(z, z0, z1), q.y - 0.12)]
					if pane[(c + pane.size() - 1) % pane.size()].y <= mid.y:
						foot.reverse()
					frame.append_array(foot)
				fields.append(frame)
				for n in g.v.size():
					if int(g.uv2[n].x + 0.5) == i:
						turns[n * 3] = number
						turns[n * 3 + 1] = hinge.x
						turns[n * 3 + 2] = hinge.y
			for field in fields:
				if _area(field) < 0.0:
					field.reverse()
				left = _cut(left, field, number, hinge)
			# The mirror goes along with the front door.
			if d == 0:
				var rest: Array = []
				for t: PackedInt32Array in left:
					var at := k.v[t[0]]
					if at.z > z0 - 0.2 and at.z < z0 + 0.35 and at.y > belt + 0.02 and absf(at.x) > _wide * 0.99 - 0.03:
						_turn(t, number, hinge)
					else:
						rest.append(t)
				left = rest
			_edges(s, z0, z1, _top(seams[d]) - 0.01, _top(seams[d + 1]) - 0.01, number, hinge)
		for t: PackedInt32Array in left:
			k.idx.append_array(t)
	_hung = turns


var _which := 0
var _hung := PackedFloat32Array() ## for the windows: the door each corner belongs to, and its hinge


static func _area(p: PackedVector2Array) -> float:
	var sum := 0.0
	for i in p.size():
		sum += p[i].cross(p[(i + 1) % p.size()])
	return sum


## Gives three corners to a door.
func _turn(t: PackedInt32Array, number: int, hinge: Vector2) -> void:
	for i in t:
		k.idx.append(k.v.size())
		k.v.append(k.v[i])
		k.n.append(k.n[i])
		k.c.append(k.c[i])
		k.uv.append(Vector2(k.uv[i].x, number))
		k.uv2.append(hinge)


## Cuts triangles along the edges of a field seen from the side. What is in it goes to the
## door; what is not is given back.
func _cut(all: Array, field: PackedVector2Array, number: int, hinge: Vector2) -> Array:
	var out := []
	var box := Rect2(field[0], Vector2.ZERO)
	for q in field:
		box = box.expand(q)
	for t: PackedInt32Array in all:
		var a := k.v[t[0]]
		var b := k.v[t[1]]
		var c := k.v[t[2]]
		if minf(a.z, minf(b.z, c.z)) >= box.end.x or maxf(a.z, maxf(b.z, c.z)) <= box.position.x or minf(a.y, minf(b.y, c.y)) >= box.end.y or maxf(a.y, maxf(b.y, c.y)) <= box.position.y:
			out.append(t)
			continue
		var inside := t # corners of what is still in, going round
		for e in field.size():
			if inside.is_empty():
				break
			var p := field[e]
			var way := (field[(e + 1) % field.size()] - p).normalized()
			var kept := PackedInt32Array()
			var off := PackedInt32Array()
			for i in inside.size():
				var u := inside[i]
				var w := inside[(i + 1) % inside.size()]
				var du := way.cross(Vector2(k.v[u].z, k.v[u].y) - p)
				var dw := way.cross(Vector2(k.v[w].z, k.v[w].y) - p)
				(kept if du >= 0.0 else off).append(u)
				if du >= 0.0 != (dw >= 0.0) and absf(du - dw) > 1e-7:
					var f := du / (du - dw)
					var n := k.v.size()
					k.v.append(k.v[u].lerp(k.v[w], f))
					k.n.append(k.n[u].lerp(k.n[w], f).normalized())
					k.c.append(k.c[u].lerp(k.c[w], f))
					k.uv.append(k.uv[u])
					k.uv2.append(k.uv2[u])
					kept.append(n)
					off.append(n)
			for i in range(1, off.size() - 1):
				out.append(PackedInt32Array([off[0], off[i], off[i + 1]]))
			inside = kept if kept.size() > 2 else PackedInt32Array()
		for i in range(1, inside.size() - 1):
			_turn(PackedInt32Array([inside[0], inside[i], inside[i + 1]]), number, hinge)
	return out


## How high the side of the car is there where its middle is `y` high, see _shell.
func _shoulder(y: float, x: float) -> float:
	var f := x / _wide
	if _which in [CarDB.DRAY, CarDB.BARROW, CarDB.AMBULANCE, CarDB.FELL, CarDB.TILLER]:
		return y - lerpf(0.012, 0.07, clampf((f - 0.95) / 0.035, 0.0, 1.0))
	if f < 0.94:
		return y - lerpf(0.008, 0.045, clampf((f - 0.86) / 0.08, 0.0, 1.0))
	return lerpf(y - 0.045, lerpf(_low + 0.16, y, 0.78), clampf((f - 0.94) / 0.045, 0.0, 1.0))


## The narrow sides of a door and of the hole it leaves.
func _edges(s: int, z0: float, z1: float, top0: float, top1: float, number: int, hinge: Vector2) -> void:
	var f := 1.0 if s == 1 else -1.0
	var x0 := f * _wide * 0.86
	var x1 := f * _wide * 0.985
	var col := MeshKit.hex("232425")
	# Over a wheel a door ends where its arch begins.
	var m := _which
	var half := CarDB.BASE[m] * 0.5
	var r := WHEEL_R[m] + WELL
	var sill := sill_of(m)
	var low0 := maxf(_well(z0, m), sill)
	var low1 := maxf(_well(z1, m), sill)
	var a0 := signf(z0) * half + r if low0 > sill else z0
	var a1 := signf(z1) * half - r if low1 > sill else z1
	var c := [Vector2(a0, sill), Vector2(a1, sill), Vector2(z1, low1), Vector2(z1, top1), Vector2(z0, top0), Vector2(z0, low0)]
	for of_door: bool in [true, false]:
		k.tag1 = Vector2(FIXED, number if of_door else 0)
		k.tag = hinge if of_door else Vector2.ZERO
		for e: Array in [[c[0], c[1]], [c[2], c[3]], [c[4], c[5]]]:
			var p: Vector2 = e[0]
			var q: Vector2 = e[1]
			# The post behind the opening is thin, for people come close to it.
			var x := f * _wide * 0.945 if not of_door and e[0] == c[2] else x0
			var a := Vector3(x, _shoulder(p.y, absf(x)) if e[0] == c[4] else p.y, p.x)
			var b := Vector3(x1, _shoulder(p.y, absf(x1)) if e[0] == c[4] else p.y, p.x)
			var d := Vector3(x1, _shoulder(q.y, absf(x1)) if e[1] == c[3] else q.y, q.x)
			var h := Vector3(x, _shoulder(q.y, absf(x)) if e[1] == c[3] else q.y, q.x)
			k.quad(a, b, d, h, col)
			k.quad(b, a, h, d, col)
	k.tag = Vector2.ZERO
	_is(FIXED)


## Where people sit in a car: how far back their hips are, in front and behind.
const SEATS_AT: Array[Vector2] = [Vector2(0.06, 0.94), Vector2(-0.04, 0.84), Vector2(-0.95, 0), Vector2(0.06, 0), Vector2(-0.09, 0), Vector2(-0.08, 0.82),
		Vector2(-0.16, 0.7), Vector2(0.0, 0.88), Vector2(0.38, 0), Vector2(0.24, 0), Vector2(-0.01, 0.86), Vector2(-2.26, 0),
		Vector2(-1.24, 0), Vector2(0.24, 0), Vector2(-0.12, 0.74), Vector2(0.01, 0.94)]

static func seat_z(m: int, seat: int) -> float:
	return SEATS_AT[m].x if seat < 2 else SEATS_AT[m].y


## Where the hips of somebody are who sits there.
static func seat_at(m: int, seat: int) -> Vector3:
	return Vector3((-0.42 if seat % 2 == 0 else 0.42) * CarDB.HALF_WIDE[m], hip_of(m), seat_z(m, seat))


static func hip_of(m: int) -> float:
	var roof := CarGlass.roof_of(m) if m != CarDB.TERN else 1.42
	return clampf(roof - 1.03, 0.27, belt_of(m) - 0.28) # room for tall ones, and the windows where their heads are


## How high the steering wheel is: at the lower edge of the windows, in a low car no higher
## than arms like to reach.
static func wheel_of(m: int) -> float:
	return minf(belt_of(m), hip_of(m) + 0.48)


## How high a car is, so far along it: 0 the front bumper, 1 the back.
static func top_at(m: int, t: float) -> float:
	var body := BODIES[m]
	var high: float = body[-1][1]
	for i in body.size() - 1:
		if body[i + 1][0] >= t:
			high = lerpf(body[i][1], body[i + 1][1], (t - body[i][0]) / maxf(body[i + 1][0] - body[i][0], 0.001))
			break
	if m == CarDB.TERN:
		return high
	var c := CarGlass.CABINS[m]
	var end: float = c[3] if m not in [CarDB.BARROW, CarDB.AMBULANCE] else 1.0 # and the box behind it
	if t <= c[0] or t >= end:
		return high
	var roof := CarGlass.roof_of(m)
	if t < c[1]:
		return maxf(high, lerpf(high, roof, (t - c[0]) / (c[1] - c[0])))
	if t > c[3]:
		return CarDB.HIGH[m]
	return roof if t < c[2] or end == 1.0 else maxf(high, lerpf(roof, high, (t - c[2]) / (c[3] - c[2])))


## How high the doors go, and where the floor is.
static func belt_of(m: int) -> float:
	var t: float = CarGlass.CABINS[m][0] if m != CarDB.TERN else 0.4
	var body := BODIES[m]
	for i in body.size() - 1:
		if body[i + 1][0] >= t:
			return lerpf(body[i][1], body[i + 1][1], (t - body[i][0]) / maxf(body[i + 1][0] - body[i][0], 0.001))
	return body[-1][1]


static func floor_of(m: int) -> float:
	return maxf(hip_of(m) - 0.26, sill_of(m))


## Somebody who sits there. The shader only shows those who do. In cars that somebody
## plays in they are drawn as themselves, see BodyMoves.
func _passenger(seat: int, m: int) -> void:
	var at := seat_at(m, seat)
	var a := BodyKit.seated(12 if m == CarDB.POLICE else [1, 6, 0, 7][seat], seat)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var from := k.v.size()
	for i in v.size():
		k.v.append(v[i] + at)
		k.uv.append(Vector2(FOLK, seat))
		k.uv2.append(Vector2(uv2[i].x, at.z + 0.02))
	k.n.append_array(a[Mesh.ARRAY_NORMAL])
	for c: Color in a[Mesh.ARRAY_COLOR]:
		k.c.append(Color(c, (at.y + 0.1) * 0.5)) # where their hips are, for car.gdshader to bend them there
	for i in idx:
		k.idx.append(from + i)


func _plain_lights() -> void:
	var ny := _lamp_y(_which)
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
	var ny := _lamp_y(m)
	var by := BUMP[m]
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
	k.at_box(Vector3(0, by - 0.02, nose - 0.0), Vector3(nw * 0.985, 0.1, 0.075), stuff, Vector2(0.98, 0.8))
	k.at_box(Vector3(0, by, tail + 0.0), Vector3(tw * 0.985, 0.11, 0.075), stuff, Vector2(0.98, 0.8))
	_is(FIXED)
	k.at_box(Vector3(0, by - 0.15, nose + 0.05), Vector3(nw * 0.9, 0.06, 0.06), _dark)
	k.at_box(Vector3(0, by - 0.15, tail - 0.05), Vector3(tw * 0.9, 0.07, 0.06), _dark)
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
			k.at_box(Vector3(0, by - 0.07, nose - 0.03), Vector3(nw * 0.6, 0.06, 0.05), _black)
			_pair(Vector3(nw * 0.78, by - 0.03, nose - 0.02), Vector3(0.12, 0.05, 0.06), _black)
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
			_pair(Vector3(nw * 0.76, _top(0.055) + 0.0, _z(0.055)), Vector3(nw * 0.15, 0.035, 0.11), lamp, Vector2(0.9, 0.6))
		CarDB.DRAY, CarDB.AMBULANCE, CarDB.BARROW, CarDB.TILLER:
			_pair(Vector3(nw * 0.78, ny - 0.02, nose + 0.01), Vector3(nw * 0.15, 0.13, 0.05), lamp)
		_:
			_pair(Vector3(nw * 0.72, ny, _z(0.014)), Vector3(nw * 0.2, 0.06, 0.07), lamp, Vector2(0.96, 0.7))
	_is(FIXED)
	_pair(Vector3(nw * 0.93, ny - 0.02, _z(0.03)), Vector3(0.03, 0.05, 0.06), amber)
	_pair(Vector3(nw * 0.66, by - 0.08, nose - 0.06), Vector3(0.07, 0.035, 0.02), lamp)
	_is(TAIL)
	match m:
		CarDB.DRAY, CarDB.AMBULANCE:
			_pair(Vector3(tw * 0.95, 0.95, tail - 0.0), Vector3(0.05, 0.28, 0.035), red)
		CarDB.BARROW:
			_pair(Vector3(tw * 0.85, 0.78, tail + 0.02), Vector3(0.12, 0.08, 0.03), red)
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
	k.at_box(Vector3(0, by + (0.1 if m != CarDB.BARROW else 0.0), tail + 0.05), Vector3(0.23, 0.065, 0.012), MeshKit.hex("d9d3bd"))
	k.at_box(Vector3(0, by + (0.1 if m != CarDB.BARROW else 0.0), tail + 0.064), Vector3(0.17, 0.028, 0.002), MeshKit.hex("2f4a7a"))
	k.at_box(Vector3(0, by - 0.03, nose - 0.085), Vector3(0.2, 0.05, 0.01), MeshKit.hex("d9d3bd"))
	for s: float in ([-1.0, 1.0] if m in [CarDB.SKIFF, CarDB.KESTREL, CarDB.REGENT, CarDB.TERN, CarDB.POLICE] else [1.0]):
		k.column(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(s * tw * 0.6, _low + 0.04, tail - 0.12)), 0.035, 0.035, 0.22, 7, _chrome)


## Doors, handles, sills.
func _flanks(m: int) -> void:
	var cab: Array = CarGlass.CABINS[m]
	_is(FIXED)
	var seams := seams_of(m)
	for t in seams:
		var y := _top(t) - 0.04
		var low := maxf(sill_of(m) + 0.04, _well(_z(t), m) + 0.01) # not across a wheel
		_pair(Vector3(_wide * _narrow(t) * 0.998 + (0.01 if m in [CarDB.POLICE, CarDB.TAXI] else 0.0), (low + y) * 0.5, _z(t)), Vector3(0.006, (y - low) * 0.5, 0.008), _black)
	for i in range(0, seams.size() - 1):
		var t := seams[i + 1] - 0.035
		_pair(Vector3(_wide + 0.006, _top(t) - 0.15, _z(t)), Vector3(0.014, 0.018, 0.075), _dark if m != CarDB.REGENT else _chrome)
	# A line of rubber or chrome below the doors, and one along the shoulder.
	var a := _z(0.5) - CarDB.BASE[m] * 0.5 + WHEEL_R[m] + 0.1
	var b := _z(0.5) + CarDB.BASE[m] * 0.5 - WHEEL_R[m] - 0.1
	_pair(Vector3(_wide * 0.99, _low + 0.05, (a + b) * 0.5), Vector3(0.03, 0.05, (b - a) * 0.5), _dark)
	if m in [CarDB.TILLER, CarDB.MORAINE]: # a board to step on
		_pair(Vector3(_wide * 0.99, _low, (a + b) * 0.5), Vector3(0.09, 0.025, (b - a) * 0.5), _black)
	if m in [CarDB.REGENT, CarDB.KESTREL, CarDB.TERN]:
		_pair(Vector3(_wide * 1.0, _low + 0.18, (a + b) * 0.5), Vector3(0.012, 0.014, (b - a) * 0.5), _chrome)
	if m in [CarDB.MORAINE, CarDB.CURLEW]: # rails on the roof
		_pair(Vector3(_wide * 0.68, _high + 0.05, _z(lerpf(cab[1], cab[2], 0.5))), Vector3(0.018, 0.018, _long * (cab[2] - cab[1]) * 0.42), _dark)
	if m not in [CarDB.BARROW, CarDB.AMBULANCE, CarDB.TERN]:
		k.box(Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(_wide * 0.3, _high + 0.1, _z(cab[2]) - 0.1)), Vector3(0.006, 0.14, 0.006), _black)


## What only one of them has.
func _extras(m: int, plain: bool) -> void:
	var white := Color.WHITE
	match m:
		CarDB.TILLER: # an open bed with something in it
			var z0 := _z(BED.x)
			var z1 := _z(BED.y)
			var top := _top(0.8)
			var w := _wide * 0.9
			_is(FIXED)
			if plain:
				k.at_box(Vector3(0, top + 0.004, (z0 + z1) * 0.5), Vector3(w * 0.92, 0.004, (z1 - z0) * 0.5), _black)
				k.at_box(Vector3(0, top + 0.06, z0 + 0.22), Vector3(w * 0.95, 0.12, 0.2), MeshKit.hex("5b6063"))
				return
			var low := top - 0.5
			var liner := MeshKit.hex("24272a")
			# Its floor and its walls, seen from above.
			k.quad(Vector3(-w, low, z1), Vector3(w, low, z1), Vector3(w, low, z0), Vector3(-w, low, z0), liner.lightened(0.06))
			k.quad(Vector3(-w, low, z0), Vector3(w, low, z0), Vector3(w, top, z0), Vector3(-w, top, z0), liner)
			k.quad(Vector3(w, low, z1), Vector3(-w, low, z1), Vector3(-w, top, z1), Vector3(w, top, z1), liner)
			k.quad(Vector3(w, low, z0), Vector3(w, low, z1), Vector3(w, top, z1), Vector3(w, top, z0), liner)
			k.quad(Vector3(-w, low, z1), Vector3(-w, low, z0), Vector3(-w, top, z0), Vector3(-w, top, z1), liner)
			var axle := CarDB.BASE[m] * 0.5
			_pair(Vector3(w - 0.14, low + 0.11, axle), Vector3(0.14, 0.13, 0.46), liner, Vector2(1.0, 0.75)) # over the wheels
			for y: float in [0.0]: # the rails round it
				_pair(Vector3(_wide * 0.925, top + 0.0, (z0 + z1) * 0.5), Vector3(_wide * 0.045, 0.022, (z1 - z0) * 0.5 + 0.03), _black)
			k.at_box(Vector3(0, top, z1 + 0.03), Vector3(_wide * 0.95, 0.022, 0.035), _black)
			k.at_box(Vector3(0, top, z0 - 0.02), Vector3(_wide * 0.95, 0.022, 0.03), _black)
			k.at_box(Vector3(0, top + 0.03, z0 + 0.24), Vector3(_wide * 0.93, 0.13, 0.22), MeshKit.hex("5b6063")) # a box for tools
			k.at_box(Vector3(0.3, low + 0.13, z0 + 1.0), Vector3(0.3, 0.13, 0.28), MeshKit.hex("8a6a40"))
		CarDB.SKIFF: # a wing
			_is(PAINT)
			k.at_box(Vector3(0, 1.07, _z(0.955)), Vector3(_wide * 0.88, 0.02, 0.14), white)
			_pair(Vector3(_wide * 0.6, 1.0, _z(0.95)), Vector3(0.025, 0.08, 0.06), white)
			if not plain:
				_is(FIXED)
				_pair(Vector3(_wide * 0.97, 0.62, 0.74), Vector3(0.036, 0.13, 0.05), _black, Vector2(1.0, 0.7))
				k.at_box(Vector3(0, _low + 0.06, tail_z()), Vector3(_wide * 0.7, 0.05, 0.1), _black)
		CarDB.KESTREL: # two stripes and a scoop
			_is(FIXED)
			for t: Array in [[0.03, 0.33], [0.88, 0.985]]:
				var at: Array[float] = [t[0]]
				for q: Array in _body: # with every bend of the hood
					if q[0] > t[0] and q[0] < t[1]:
						at.append(q[0])
				at.append(t[1])
				for i in at.size() - 1:
					var a := at[i]
					var b := at[i + 1]
					for s: float in [-0.2, 0.2]:
						k.quad(Vector3(s - 0.11, _top(a) + 0.02, _z(a)), Vector3(s - 0.11, _top(b) + 0.02, _z(b)), Vector3(s + 0.11, _top(b) + 0.02, _z(b)), Vector3(s + 0.11, _top(a) + 0.02, _z(a)), MeshKit.hex("e8e4d8"))
			if not plain:
				_is(PAINT)
				k.at_box(Vector3(0, _top(0.22) + 0.04, _z(0.22)), Vector3(0.085, 0.05, 0.4), white, Vector2(0.8, 0.8)) # between the stripes
				k.at_box(Vector3(0, _top(0.97) + 0.05, _z(0.97)), Vector3(_wide * 0.85, 0.025, 0.08), white)
		CarDB.POLICE:
			_bar(0.55, plain)
			_is(FIXED)
			# White doors with a stripe of blue.
			var y := 0.68
			var arch := CarDB.BASE[m] * 0.5 - WHEEL_R[m] - WELL - 0.03
			var from: float = CarGlass.DOORS[m][0]
			_pair(Vector3(_wide * 1.004, y, (from + arch) * 0.5), Vector3(0.004, 0.2, (arch - from) * 0.5), MeshKit.hex("eceae2"))
			_pair(Vector3(_wide * 1.01, y - 0.07, 0), Vector3(0.004, 0.035, arch), MeshKit.hex("1f4fb0"))
			if not plain:
				k.at_box(Vector3(0, 0.6, _z(0.0) - 0.12), Vector3(0.36, 0.2, 0.03), _black)
				_pair(Vector3(0.3, 0.45, _z(0.0) - 0.08), Vector3(0.03, 0.1, 0.06), _black)
		CarDB.DRAY: # a door that slides, on the side of the curb, and two at the back
			if not plain:
				_is(FIXED)
				var y0 := _low + 0.12
				var y1 := _high - 0.2
				for z: float in [-0.42, 0.82]:
					k.at_box(Vector3(_wide * 0.996, (y0 + 1.09) * 0.5, z), Vector3(0.008, (1.09 - y0) * 0.5, 0.008), _black)
				k.at_box(Vector3(_wide * 0.996, 1.0, 1.55), Vector3(0.014, 0.022, 0.72), _black) # its rail
				k.at_box(Vector3(_wide + 0.004, 0.92, -0.28), Vector3(0.016, 0.02, 0.08), _dark)
				k.at_box(Vector3(0, (y0 + y1) * 0.5, _z(1.0) + 0.004), Vector3(0.009, (y1 - y0) * 0.5, 0.012), _black)
				_pair(Vector3(_wide * 0.995, _low + 0.22, 0.1), Vector3(0.02, 0.05, CarDB.BASE[m] * 0.5 - WHEEL_R[m] - 0.22), _dark)
		CarDB.AMBULANCE: # a box with everything in it
			_is(FIXED)
			var z0 := _z(0.375)
			var z1 := _z(0.99)
			k.at_box(Vector3(0, (1.1 + _high) * 0.5 - 0.04, (z0 + z1) * 0.5), Vector3(_wide * 1.01, (_high - 1.18) * 0.5, (z1 - z0) * 0.5), MeshKit.hex("eceae2"))
			for y: float in [1.45]:
				_pair(Vector3(_wide * 1.015, y, (z0 + z1) * 0.5), Vector3(0.006, 0.1, (z1 - z0) * 0.5), MeshKit.hex("c43a2e"))
			_pair(Vector3(_wide * 1.002, 0.95, 0), Vector3(0.006, 0.045, _long * 0.36), MeshKit.hex("c43a2e")) # over the wheels
			if not plain:
				_pair(Vector3(_wide * 1.02, 2.05, _z(0.68)), Vector3(0.004, 0.29, 0.095), MeshKit.hex("1f6fb0"))
				_pair(Vector3(_wide * 1.02, 2.05, _z(0.68)), Vector3(0.0045, 0.095, 0.29), MeshKit.hex("1f6fb0"))
				k.at_box(Vector3(0, 1.6, z1 + 0.005), Vector3(0.01, 0.95, 0.006), _black)
				_pair(Vector3(0.47, 1.95, z1 + 0.005), Vector3(0.3, 0.27, 0.006), _glass)
			_bar(0.31, plain)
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
					_pair(Vector3(_wide * 1.006, 0.68 + q * 0.07, _z(t + (0.0175 if q == 1 else 0.0))), Vector3(0.004, 0.035, _long * 0.00875), _black)
			if not plain:
				k.at_box(Vector3(0, _high + 0.1, _z(0.55) - 0.122), Vector3(0.24, 0.045, 0.004), _black)
		CarDB.BARROW when _plated:
			_steel(plain)
		CarDB.BARROW: # the box
			var z0 := _z(0.285)
			var z1 := _z(0.99)
			_is(FIXED)
			k.at_box(Vector3(0, (1.05 + _high) * 0.5, (z0 + z1) * 0.5), Vector3(_wide, (_high - 1.05) * 0.5, (z1 - z0) * 0.5), MeshKit.hex("e4e0d4"))
			_is(PAINT)
			_pair(Vector3(_wide * 1.004, 2.15, (z0 + z1) * 0.5), Vector3(0.006, 0.36, (z1 - z0) * 0.42), white)
			if not plain:
				_is(FIXED)
				for y: float in [1.09, _high - 0.03]:
					_pair(Vector3(_wide * 1.0, y, (z0 + z1) * 0.5), Vector3(0.02, 0.045, (z1 - z0) * 0.5), _chrome)
				for i in 7: # a roller door
					k.at_box(Vector3(0, 1.25 + i * 0.28, z1 + 0.004), Vector3(_wide * 0.86, 0.13, 0.012), MeshKit.hex("c9c4b6"))
				k.at_box(Vector3(0, BUMP[m] - 0.02, z1 + 0.1), Vector3(_wide * 0.8, 0.05, 0.12), _dark)
		CarDB.TERN: # no roof, only a screen
			var ya := _top(0.4)
			if plain:
				_is(FIXED)
				var z0 := _z(0.36)
				var z1 := _z(0.72)
				k.at_box(Vector3(0, ya + 0.022, (z0 + z1) * 0.5), Vector3(_wide * 0.78, 0.008, (z1 - z0) * 0.5), _black)
				for s: float in [-0.38, 0.38]:
					k.at_box(Vector3(s, ya + 0.2, _z(0.6)), Vector3(0.23, 0.2, 0.09), MeshKit.hex("b08a5c"))
			var a := Vector3(_wide * 0.86, ya - 0.02, _z(0.335))
			var b := Vector3(_wide * 0.74, _high, _z(0.42))
			_is(PAINT)
			for s: float in [-1.0, 1.0]:
				var f := Vector3(s, 1, 1)
				k.quad(a * f + Vector3(-0.03, 0, 0), a * f + Vector3(0.03, 0, 0), b * f + Vector3(0.03, 0, 0), b * f + Vector3(-0.03, 0, 0), white)
				k.quad(a * f + Vector3(0.03, 0, 0.045), a * f + Vector3(-0.03, 0, 0.045), b * f + Vector3(-0.03, 0, 0.045), b * f + Vector3(0.03, 0, 0.045), white)
				for e: float in [-1.0, 1.0]: # its narrow sides
					var u := [a * f + Vector3(e * 0.03, 0, 0), a * f + Vector3(e * 0.03, 0, 0.045), b * f + Vector3(e * 0.03, 0, 0.045), b * f + Vector3(e * 0.03, 0, 0)]
					if e > 0.0:
						u.reverse()
					k.quad(u[0], u[1], u[2], u[3], white)
			k.at_box(b * Vector3(0, 1, 1), Vector3(b.x, 0.025, 0.03), white)
			if plain:
				_is(GLASS)
				k.quad(a, a * FLIP, b * FLIP, b, _glass)
				k.quad(a * FLIP, a, b, b * FLIP, _glass)
			else:
				_glaze(PackedVector3Array([a, a * FLIP, b * FLIP, b]), 0)
				_is(PAINT)
				_pair(Vector3(_wide + 0.05, ya + 0.12, _z(0.37)), Vector3(0.09, 0.055, 0.045), white)
				_is(FIXED)
				k.at_box(Vector3(0, ya + 0.08, _z(0.76)), Vector3(_wide * 0.8, 0.07, 0.16), MeshKit.hex("2f2a26"), Vector2(0.95, 0.7))
		CarDB.FELL: # a spare wheel, wide wings, lamps on the roof
			_is(FIXED)
			k.column(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.12, 1.08, _z(1.0))), 0.4, 0.4, 0.22, 12 if not plain else 7, _black)
			if not plain:
				k.column(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.12, 1.08, _z(1.0) + 0.2)), 0.2, 0.18, 0.04, 8, _chrome)
				for i in 4:
					k.at_box(Vector3(-0.45 + i * 0.3, _high + 0.07, _z(0.37)), Vector3(0.1, 0.07, 0.06), _black)
				_is(HEAD)
				for i in 4:
					k.at_box(Vector3(-0.45 + i * 0.3, _high + 0.07, _z(0.37) - 0.065), Vector3(0.08, 0.055, 0.006), MeshKit.hex("efeadb"))
				_is(FIXED)
				k.at_box(Vector3(0, BUMP[m], _z(0.0) - 0.1), Vector3(_wide * 0.5, 0.07, 0.07), _dark)


const STEEL := Color("a9b0b0")

## A box of plates with rivets along their edges, slits to shoot from, a door for whoever
## fetches the money and two at the back.
func _steel(plain: bool) -> void:
	var z0 := _z(0.285)
	var z1 := _z(0.99)
	var mid := (z0 + z1) * 0.5
	var long := (z1 - z0) * 0.5
	var high := _high - 0.12
	_is(PAINT)
	k.at_box(Vector3(0, (0.95 + high) * 0.5, mid), Vector3(_wide, (high - 0.95) * 0.5, long), Color.WHITE)
	k.at_box(Vector3(0, high + 0.05, mid), Vector3(_wide * 0.97, 0.05, long * 0.99), Color.WHITE, Vector2(0.93, 0.97))
	_is(FIXED)
	var blue := MeshKit.hex("1d3354")
	var gold := MeshKit.hex("c79a35")
	_pair(Vector3(_wide * 1.004, 1.5, mid), Vector3(0.006, 0.17, long), blue)
	_pair(Vector3(_wide * 1.006, 1.7, mid), Vector3(0.006, 0.022, long), gold)
	_pair(Vector3(_wide * 1.006, 1.3, mid), Vector3(0.006, 0.022, long), gold)
	if plain:
		return
	var edge := MeshKit.hex("7d8686")
	for y: float in [0.99, high - 0.04]:
		_pair(Vector3(_wide * 1.004, y, mid), Vector3(0.014, 0.04, long), edge)
	for z: float in [z0 + 0.03, lerpf(z0, z1, 0.38), lerpf(z0, z1, 0.7), z1 - 0.03]:
		_pair(Vector3(_wide * 1.004, (0.95 + high) * 0.5, z), Vector3(0.012, (high - 0.95) * 0.5, 0.035), edge)
		for i in 9: # rivets
			_pair(Vector3(_wide + 0.02, 1.04 + i * (high - 1.12) / 8.0, z), Vector3(0.007, 0.011, 0.011), MeshKit.hex("5e6767"))
	for z: float in [lerpf(z0, z1, 0.2), lerpf(z0, z1, 0.86)]: # a small window, and the hole below it
		_pair(Vector3(_wide + 0.008, 2.06, z), Vector3(0.012, 0.11, 0.2), _black)
		_pair(Vector3(_wide + 0.016, 2.06, z), Vector3(0.01, 0.08, 0.17), _glass)
		_pair(Vector3(_wide + 0.02, 1.86, z), Vector3(0.012, 0.045, 0.045), _dark)
	var door := lerpf(z0, z1, 0.54) # the door at its side
	_pair(Vector3(_wide + 0.004, 1.62, door), Vector3(0.012, 0.66, 0.36), edge)
	_pair(Vector3(_wide + 0.01, 1.62, door), Vector3(0.012, 0.62, 0.325), MeshKit.hex("99a1a1"))
	_pair(Vector3(_wide + 0.03, 1.45, door + 0.22), Vector3(0.018, 0.09, 0.018), _black)
	_pair(Vector3(_wide + 0.05, 0.62, door), Vector3(0.1, 0.02, 0.32), _black) # a step
	# The back.
	_pair(Vector3(_wide * 0.45, 1.66, z1 + 0.006), Vector3(_wide * 0.41, 0.66, 0.014), MeshKit.hex("99a1a1"))
	k.at_box(Vector3(0, 1.66, z1 + 0.012), Vector3(0.02, 0.68, 0.016), edge)
	_pair(Vector3(0.1, 1.55, z1 + 0.035), Vector3(0.018, 0.34, 0.018), _black)
	_pair(Vector3(_wide * 0.45, 2.02, z1 + 0.018), Vector3(0.17, 0.08, 0.012), _glass)
	k.at_box(Vector3(0, BUMP[CarDB.BARROW] - 0.02, z1 + 0.12), Vector3(_wide * 0.9, 0.06, 0.16), _dark)
	# On its roof: a lamp at each corner, and vents.
	for s: float in [-1.0, 1.0]:
		k.at_box(Vector3(s * _wide * 0.72, high + 0.13, z0 + 0.12), Vector3(0.07, 0.045, 0.045), MeshKit.hex("d98a2b"))
		k.at_box(Vector3(s * _wide * 0.72, high + 0.13, z1 - 0.12), Vector3(0.07, 0.045, 0.045), MeshKit.hex("b3322a"))
	k.column(Transform3D(Basis.IDENTITY, Vector3(0, high + 0.1, mid)), 0.2, 0.17, 0.1, 10, edge)
	# Bars before the windshield, and a heavy bumper.
	k.at_box(Vector3(0, BUMP[CarDB.BARROW] + 0.02, _z(0.0) - 0.1), Vector3(_wide * 0.96, 0.13, 0.07), _dark)


## Where the headlamps are, the one on the right.
static func lamp_at(m: int) -> Vector3:
	return _lamp_places[m * 2]


## And its rear light.
static func tail_at(m: int) -> Vector3:
	return _lamp_places[m * 2 + 1]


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
			# The arch: from far off a dark disc, near by a hollow in the body, and round it
			# a lip that stands out a little.
			var x := s * _wide * _narrow(z / _long + 0.5)
			var bare := m == CarDB.BARROW and f > 0.0 # under the box, not in a body
			if bare:
				k.at_box(Vector3(s * (_wide - 0.38), r, z), Vector3(0.16, r * 0.98, r * 0.7), _black) # the inner one of two
				k.at_box(Vector3(s * 0.4, r, z), Vector3(0.42, 0.07, 0.07), _black)
			elif plain:
				k.column(Transform3D(out, Vector3(x - s * 0.12, r + 0.02, z)), r + 0.07, r + 0.07, 0.126, 8, _black)
			else:
				var deep := s * (_wide - (DEEP if f < 0.0 else 0.27)) # behind, the seat is next to it
				var mid := Vector3(deep, r + 0.02, z)
				var before := Vector3(0, 0.16, z + r + WELL)
				for i in 12:
					var a := PI * i / 11.0
					var now := Vector3(0, r + 0.02 + sin(a) * (r + WELL), z + cos(a) * (r + WELL)) if i < 11 else Vector3(0, 0.16, z - r - WELL)
					if i == 0:
						now = Vector3(0, r + 0.02, z + r + WELL)
					var o := Vector3(x * 0.985, 0, 0)
					# Under a low bonnet it slopes down towards the engine.
					var p0 := Vector3(deep, minf(before.y, _top(before.z / _long + 0.5) - 0.05), before.z)
					var p1 := Vector3(deep, minf(now.y, _top(now.z / _long + 0.5) - 0.05), now.z)
					if s > 0.0:
						k.quad(before + o, p0, p1, now + o, _black)
						k.tri(mid, p1, p0, _black)
					else:
						k.quad(p0, before + o, now + o, p1, _black)
						k.tri(mid, p0, p1, _black)
					before = now
			if not plain and not bare:
				var plastic := m in [CarDB.FELL, CarDB.MORAINE, CarDB.TILLER, CarDB.DRAY]
				_is(FIXED if plastic else PAINT)
				var wide := 0.075 if plastic else 0.035
				var lift := 0.13 if m == CarDB.FELL else (0.05 if plastic else 0.018)
				for i in 12:
					var a := -0.12 + (PI + 0.24) * i / 12.0
					var b := -0.12 + (PI + 0.24) * (i + 1) / 12.0
					var r0 := r + WELL - 0.012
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
