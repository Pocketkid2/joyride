class_name CraftKit
extends RefCounted
## The boats, each in two shapes: one for near by, with rails, seats and windows one can see
## through, and a plainer one for further off.
##
## A hull is given as ribs from the bow to the stern: how far back each is, how wide and how
## high its upper edge, how wide and how high the edge where side and bottom meet, and how
## deep the keel. All of it in metres, from the middle of the boat at the water line. They
## are drawn after photos of boats of their kind.

## What a face belongs to, see craft.gdshader.
enum { FIXED, PAINT, GLASS, RED, GREEN, SWIVEL, SAIL, WHITE, SOFT }

const FAR_FROM := 110.0 ## metres from which the plain shape will do

const RIBS: Array[Array] = [
	[[-1.55, 0.06, 0.52, 0.04, 0.44, 0.36], [-1.3, 0.3, 0.5, 0.2, 0.2, 0.04], [-0.9, 0.47, 0.46, 0.38, 0.06, -0.15], [-0.3, 0.57, 0.4, 0.5, 0.0, -0.24], [0.6, 0.59, 0.34, 0.53, -0.03, -0.26], [1.5, 0.55, 0.3, 0.5, -0.04, -0.22]], # Sprat
	[[-2.45, 0.5, 0.64, 0.38, 0.42, 0.42], [-2.1, 0.62, 0.58, 0.5, 0.14, 0.12], [-1.5, 0.78, 0.51, 0.66, -0.05, -0.08], [-0.5, 0.91, 0.46, 0.78, -0.14, -0.17], [2.0, 0.93, 0.45, 0.8, -0.14, -0.17], [2.42, 0.92, 0.5, 0.78, -0.12, -0.15]], # Minnow
	[[-2.85, 0.1, 0.74, 0.06, 0.6, 0.46], [-2.2, 0.55, 0.6, 0.35, 0.22, -0.02], [-1.3, 0.8, 0.46, 0.66, 0.06, -0.28], [0.0, 0.85, 0.4, 0.76, 0.0, -0.36], [2.75, 0.84, 0.4, 0.75, 0.0, -0.36]], # Herring
	[[-4.2, 0.08, 1.44, 0.05, 1.22, 1.0], [-3.9, 0.45, 1.4, 0.2, 0.86, 0.42], [-3.2, 0.86, 1.3, 0.5, 0.44, -0.08], [-2.2, 1.16, 1.19, 0.85, 0.2, -0.36], [-1.0, 1.3, 1.09, 1.05, 0.06, -0.46], [1.0, 1.35, 1.0, 1.12, 0.0, -0.5], [3.6, 1.3, 0.97, 1.08, -0.02, -0.45]], # Marlin
	[[-5.8, 0.04, 1.0, 0.02, 0.9, 0.84], [-5.0, 0.4, 1.02, 0.2, 0.62, 0.36], [-3.8, 0.76, 1.02, 0.5, 0.36, -0.02], [-2.2, 1.05, 0.99, 0.78, 0.16, -0.32], [0.0, 1.22, 0.93, 0.95, 0.04, -0.48], [2.5, 1.25, 0.88, 1.0, 0.0, -0.5], [5.3, 1.15, 0.8, 0.95, -0.02, -0.45]], # Barracuda
	[[-5.1, 0.1, 1.78, 0.05, 1.5, 1.28], [-4.5, 0.72, 1.7, 0.35, 1.0, 0.45], [-3.4, 1.26, 1.57, 0.8, 0.5, -0.25], [-1.8, 1.6, 1.42, 1.2, 0.2, -0.62], [0.5, 1.7, 1.3, 1.42, 0.05, -0.8], [4.8, 1.6, 1.22, 1.36, 0.0, -0.7]], # Grouper
	[[-5.4, 0.05, 1.26, 0.03, 0.9, 0.35], [-4.4, 0.62, 1.2, 0.4, 0.3, -0.12], [-2.5, 1.3, 1.12, 1.02, 0.05, -0.38], [0.0, 1.72, 1.06, 1.42, -0.08, -0.5], [2.8, 1.66, 1.04, 1.32, 0.0, -0.38], [5.3, 1.28, 1.06, 0.96, 0.26, 0.1]], # Halyard
	[[-8.2, 0.16, 3.35, 0.1, 2.5, 1.9], [-7.4, 1.05, 3.2, 0.5, 1.5, 0.4], [-5.8, 2.1, 2.78, 1.45, 0.55, -0.9], [-3.0, 2.66, 2.2, 2.25, 0.05, -1.65], [1.5, 2.7, 1.72, 2.45, -0.15, -1.9], [6.0, 2.6, 1.7, 2.3, 0.0, -1.5], [8.1, 2.2, 1.85, 1.75, 0.55, 0.2]], # Haddock
	[[-13.5, 0.15, 4.05, 0.08, 3.1, 2.5], [-12.2, 1.15, 3.9, 0.5, 1.9, 0.9], [-9.5, 2.35, 3.6, 1.55, 0.85, -0.6], [-5.5, 3.05, 3.15, 2.5, 0.25, -1.4], [1.0, 3.15, 2.6, 2.8, 0.0, -1.7], [8.0, 3.06, 2.4, 2.7, 0.0, -1.5], [12.2, 2.9, 2.35, 2.5, 0.2, -0.5]], # Meridian
]
## Where the hands of whoever is at the wheel are, and how far apart.
const HELM: Array[Vector4] = [
	Vector4(0, 0.98, -0.42, 0.62), Vector4(0.02, 0.68, 1.98, 0.0), Vector4(0, 1.32, 0.16, 0.3), Vector4(-0.36, 1.46, 0.1, 0.32), Vector4(0.44, 0.98, 0.66, 0.3),
	Vector4(0.62, 1.8, -0.84, 0.32), Vector4(0, 1.42, 3.94, 0.62), Vector4(0.5, 3.36, -3.82, 0.4), Vector4(0.75, 5.62, -3.46, 0.36),
]

static var _near := {} ## model, and with its sails up plus 100 -> mesh
static var _far := {}

var k := MeshKit.new()
var g := MeshKit.new() ## windows one can see through
var plain := false
var under_way := false
var _ribs: Array = []

var _white := MeshKit.hex("e6e8e4")
var _black := MeshKit.hex("1b1e21")
var _steel := MeshKit.hex("b9c0c2")
var _rubber := MeshKit.hex("2c3034")
var _teak := MeshKit.hex("a77f52")
var _deck_grey := MeshKit.hex("b7bab4")
var _keel := MeshKit.hex("6f2a24")
var _pane := MeshKit.hex("14202a")


static func forget() -> void:
	_near.clear()
	_far.clear()


static func has_sails(m: int) -> bool:
	return m == CarDB.HALYARD


## `going` once somebody is at the wheel: a sailing boat has its sails up then.
static func near(m: int, going := false) -> ArrayMesh:
	var key := m + (100 if going and has_sails(m) else 0)
	if not _near.has(key):
		_near[key] = CraftKit.new()._make(m, false, key != m)
	return _near[key]


static func far(m: int, going := false) -> ArrayMesh:
	var key := m + (100 if going and has_sails(m) else 0)
	if not _far.has(key):
		_far[key] = CraftKit.new()._make(m, true, key != m)
	return _far[key]


func _make(m: int, p_plain: bool, going: bool) -> ArrayMesh:
	plain = p_plain
	under_way = going
	_ribs = RIBS[m - CraftDB.FIRST]
	match m:
		CarDB.SPRAT: _sprat()
		CarDB.MINNOW: _minnow()
		CarDB.HERRING: _herring()
		CarDB.MARLIN: _marlin()
		CarDB.BARRACUDA: _barracuda()
		CarDB.GROUPER: _grouper()
		CarDB.HALYARD: _halyard()
		CarDB.HADDOCK: _haddock()
		CarDB.MERIDIAN: _meridian()
	var mesh := MeshKit.to_mesh(k.arrays(), Looks.material("craft"))
	if not g.is_empty():
		var panes := g.arrays()
		var hung := PackedFloat32Array()
		hung.resize(g.v.size() * 3)
		panes[Mesh.ARRAY_CUSTOM0] = hung
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, panes, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		mesh.surface_set_material(1, Looks.material("glass"))
	return mesh


# ------------------------------------------------------------ what they are made of

func _is(part: int) -> void:
	k.tag1 = Vector2(part, 0)


## A rib anywhere, between those that are given.
func _rib(z: float) -> Array[float]:
	var a: Array = _ribs[0]
	var b: Array = _ribs[0]
	for r: Array in _ribs:
		b = r
		if r[0] >= z:
			break
		a = r
	var t := clampf((z - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
	var out: Array[float] = [z]
	for i in range(1, 6):
		out.append(lerpf(a[i], b[i], t))
	return out


## How wide the hull is that high up.
func _wide_at(z: float, y: float) -> float:
	var r := _rib(z)
	return lerpf(r[3], r[1], clampf((y - r[4]) / maxf(r[2] - r[4], 0.01), 0.0, 1.0))


## All the ribs between two places, and those two.
func _between(z0: float, z1: float) -> Array[float]:
	var out: Array[float] = [z0]
	for r: Array in _ribs:
		if r[0] > z0 + 0.05 and r[0] < z1 - 0.05:
			out.append(r[0])
	out.append(z1)
	return out


## Both sides of something that is the same on either: four corners, anticlockwise as seen
## from the right.
func _both(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color) -> void:
	const FLIP := Vector3(-1, 1, 1)
	k.quad(p0, p1, p2, p3, col)
	k.quad(p3 * FLIP, p2 * FLIP, p1 * FLIP, p0 * FLIP, col)


## The hull. `bands` are its sides from the edge above the bottom up: how far up each goes,
## its colour, and whether that is the paint.
func _hull(bottom: Color, bands: Array) -> void:
	for i in _ribs.size() - 1:
		var a: Array = _ribs[i]
		var b: Array = _ribs[i + 1]
		_is(FIXED)
		_both(Vector3(0, b[5], b[0]), Vector3(0, a[5], a[0]), Vector3(a[3], a[4], a[0]), Vector3(b[3], b[4], b[0]), bottom)
		var from := 0.0
		for band: Array in bands:
			_is(PAINT if band[2] else FIXED)
			var p: Array[Vector3] = []
			for q: Array in [[b, from], [a, from], [a, band[0]], [b, band[0]]]:
				var r: Array = q[0]
				p.append(Vector3(lerpf(r[3], r[1], q[1]), lerpf(r[4], r[2], q[1]), r[0]))
			_both(p[0], p[1], p[2], p[3], band[1])
			from = band[0]
	for end: int in [0, _ribs.size() - 1]:
		var r: Array = _ribs[end]
		var from := 0.0
		for band: Array in bands:
			_is(PAINT if band[2] else FIXED)
			var lo := Vector3(lerpf(r[3], r[1], from), lerpf(r[4], r[2], from), r[0])
			var hi := Vector3(lerpf(r[3], r[1], band[0]), lerpf(r[4], r[2], band[0]), r[0])
			const FLIP := Vector3(-1, 1, 1)
			if end == 0:
				k.quad(lo, lo * FLIP, hi * FLIP, hi, band[1])
			else:
				k.quad(lo * FLIP, lo, hi, hi * FLIP, band[1])
			from = band[0]
		_is(FIXED)
		var c := Vector3(r[3], r[4], r[0])
		var low := Vector3(0, r[5], r[0])
		if end == 0:
			k.tri(c, low, Vector3(-c.x, c.y, c.z), bottom)
		else:
			k.tri(Vector3(-c.x, c.y, c.z), low, c, bottom)


## A closed deck from side to side, a little higher in the middle.
func _deck(z0: float, z1: float, col: Color, crown := 0.04, part := FIXED) -> void:
	_is(part)
	var row := _between(z0, z1)
	for i in row.size() - 1:
		var a := _rib(row[i])
		var b := _rib(row[i + 1])
		var ma := Vector3(0, a[2] + crown * a[1], a[0])
		var mb := Vector3(0, b[2] + crown * b[1], b[0])
		k.quad(ma, mb, Vector3(b[1], b[2], b[0]), Vector3(a[1], a[2], a[0]), col)
		k.quad(Vector3(-a[1], a[2], a[0]), Vector3(-b[1], b[2], b[0]), mb, ma, col)


## Where the boat is open: the edge all round, the sides inside, and the floor.
func _open(z0: float, z1: float, floor_y: float, rim: float, edge: Color, inside: Color, ground: Color, part := FIXED) -> void:
	var row := _between(z0, z1)
	var inner := func(z: float) -> Array[Vector3]:
		var r := _rib(z)
		var top := Vector3(maxf(r[1] - rim, 0.05), r[2], z)
		return [Vector3(r[1], r[2], z), top, Vector3(minf(top.x, _wide_at(z, floor_y) - 0.05), floor_y, z)]
	for i in row.size() - 1:
		var a: Array[Vector3] = inner.call(row[i])
		var b: Array[Vector3] = inner.call(row[i + 1])
		_is(part)
		_both(a[1], b[1], b[0], a[0], edge)
		_is(FIXED)
		_both(a[2], b[2], b[1], a[1], inside)
		_is(SOFT)
		const FLIP := Vector3(-1, 1, 1)
		k.quad(a[2] * FLIP, b[2] * FLIP, b[2], a[2], ground)
	_is(FIXED)
	var f: Array[Vector3] = inner.call(z0)
	var l: Array[Vector3] = inner.call(z1)
	const FLIP := Vector3(-1, 1, 1)
	k.quad(f[2] * FLIP, f[2], f[1], f[1] * FLIP, inside)
	k.quad(l[2], l[2] * FLIP, l[1] * FLIP, l[1], inside)


## Something long with a flat top: how far back, how wide and how high below, how wide and
## how high above, for each of its ribs.
func _ridge(rows: Array, side: Color, top: Color, part := FIXED) -> void:
	_is(part)
	const FLIP := Vector3(-1, 1, 1)
	for i in rows.size() - 1:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		_both(Vector3(b[1], b[2], b[0]), Vector3(a[1], a[2], a[0]), Vector3(a[3], a[4], a[0]), Vector3(b[3], b[4], b[0]), side)
		k.quad(Vector3(-a[3], a[4], a[0]), Vector3(-b[3], b[4], b[0]), Vector3(b[3], b[4], b[0]), Vector3(a[3], a[4], a[0]), top)
	var f: Array = rows[0]
	var l: Array = rows[-1]
	k.quad(Vector3(f[1], f[2], f[0]), Vector3(-f[1], f[2], f[0]), Vector3(-f[3], f[4], f[0]), Vector3(f[3], f[4], f[0]), side)
	k.quad(Vector3(-l[1], l[2], l[0]), Vector3(l[1], l[2], l[0]), Vector3(l[3], l[4], l[0]), Vector3(-l[3], l[4], l[0]), side)


func _box(at: Vector3, half: Vector3, col: Color, top := Vector2.ONE) -> void:
	k.at_box(at, half, col, top)


func _pair(at: Vector3, half: Vector3, col: Color, top := Vector2.ONE) -> void:
	k.at_box(at, half, col, top)
	k.at_box(at * Vector3(-1, 1, 1), half, col, top)


## A pipe from one place to another. From further off nobody sees the thin ones.
func _pipe(a: Vector3, b: Vector3, r: float, col: Color, always := false, sides := 5) -> void:
	if plain and not always:
		return
	var way := b - a
	var up := way.normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	k.column(Transform3D(Basis(x, up, x.cross(up)), a), r, r, way.length(), 3 if plain else sides, col, r > 0.05)


func _pipes(points: PackedVector3Array, r: float, col: Color) -> void:
	for i in points.size() - 1:
		_pipe(points[i], points[i + 1], r, col)


func _pipes_both(points: PackedVector3Array, r: float, col: Color) -> void:
	_pipes(points, r, col)
	var other := PackedVector3Array()
	for p in points:
		other.append(p * Vector3(-1, 1, 1))
	_pipes(other, r, col)


## A soft tube along some points.
func _hose(points: PackedVector3Array, radii: PackedFloat32Array, col: Color, part := PAINT) -> void:
	_is(part)
	var sides := 6 if plain else 10
	var rings: Array[PackedVector3Array] = []
	for i in points.size():
		var way := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var x := Vector3.UP.cross(way).normalized()
		var y := way.cross(x)
		var ring := PackedVector3Array()
		for s in sides:
			var a := TAU * s / sides
			ring.append(points[i] + (x * cos(a) + y * sin(a)) * radii[i])
		rings.append(ring)
	for i in rings.size() - 1:
		for s in sides:
			var t := (s + 1) % sides
			k.quad(rings[i][s], rings[i][t], rings[i + 1][t], rings[i + 1][s], col)
	for end: int in [0, rings.size() - 1]:
		for s in range(1, sides - 1):
			if end == 0:
				k.tri(rings[0][0], rings[0][s + 1], rings[0][s], col)
			else:
				k.tri(rings[end][0], rings[end][s], rings[end][s + 1], col)


## Windows on a wall that is given by its corners, below and above, from left to right as
## one sees it: each from where to where, from 0 to 1.
func _windows(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, rects: Array) -> void:
	_is(GLASS)
	var n := (p1 - p0).cross(p3 - p0).normalized() * 0.015
	for r: Array in rects:
		var at := func(u: float, v: float) -> Vector3:
			return p0.lerp(p1, u).lerp(p3.lerp(p2, u), v) + n
		k.quad(at.call(r[0], r[2]), at.call(r[1], r[2]), at.call(r[1], r[3]), at.call(r[0], r[3]), _pane)


## The walls of a cabin with dark windows. `rake` is how far its front leans back, `back`
## how far its end leans forward, `taper` how much narrower it is above.
func _cabin(z0: float, z1: float, wide: float, y0: float, y1: float, rake: float, back: float, taper: float, col: Color, sides: Array, front: Array, part := FIXED, narrow := 1.0) -> void:
	const FLIP := Vector3(-1, 1, 1)
	var a := Vector3(wide * narrow, y0, z0)
	var b := Vector3(wide, y0, z1)
	var c := Vector3(wide * taper, y1, z1 - back)
	var d := Vector3(wide * narrow * taper, y1, z0 + rake)
	_is(part)
	k.quad(b, a, d, c, col)
	k.quad(a * FLIP, b * FLIP, c * FLIP, d * FLIP, col)
	k.quad(a, a * FLIP, d * FLIP, d, col)
	k.quad(b * FLIP, b, c, c * FLIP, col)
	k.quad(d * FLIP, c * FLIP, c, d, col)
	_windows(b, a, d, c, sides)
	var other: Array = []
	for r: Array in sides:
		other.append([1.0 - r[1], 1.0 - r[0], r[2], r[3]])
	_windows(a * FLIP, b * FLIP, c * FLIP, d * FLIP, other)
	_windows(a, a * FLIP, d * FLIP, d, front)


## A wheelhouse one can see into: walls up to the windows, posts, glass and a roof.
func _wheelhouse(z0: float, z1: float, wide: float, floor_y: float, sill: float, top: float, rake: float, back: float, taper: float, posts: int, col: Color, roof: Color, part := FIXED) -> void:
	const FLIP := Vector3(-1, 1, 1)
	var narrow := 0.9
	var low := [Vector3(wide * narrow, floor_y, z0), Vector3(wide, floor_y, z1)]
	var t := (sill - floor_y) / (top - floor_y)
	var over := [Vector3(wide * narrow * taper, top, z0 + rake), Vector3(wide * taper, top, z1 - back)]
	var mid := [low[0].lerp(over[0], t), low[1].lerp(over[1], t)]
	_is(part)
	for out: float in [1.0, -1.0]: # from outside, and from inside
		var s := func(p: Vector3) -> Vector3:
			return p - Vector3(0.05, 0, 0.05 * signf(p.z - (z0 + z1) * 0.5)) if out < 0.0 else p
		var a: Vector3 = s.call(low[0])
		var b: Vector3 = s.call(low[1])
		var c: Vector3 = s.call(mid[1])
		var d: Vector3 = s.call(mid[0])
		if out > 0.0:
			k.quad(b, a, d, c, col)
			k.quad(a * FLIP, b * FLIP, c * FLIP, d * FLIP, col)
			k.quad(a, a * FLIP, d * FLIP, d, col)
		else:
			k.quad(a, b, c, d, col)
			k.quad(b * FLIP, a * FLIP, d * FLIP, c * FLIP, col)
			k.quad(a * FLIP, a, d, d * FLIP, col)
			_both(d, c, mid[1], mid[0], col)
			k.quad(d, d * FLIP, mid[0] * FLIP, mid[0], col)
	# Behind it is open in the middle, for a door.
	var door := wide * 0.42
	for x: float in [1.0, -1.0]:
		var e := [Vector3(door * x, floor_y, z1), Vector3(wide * x, floor_y, z1), Vector3(wide * taper * x, top, z1 - back), Vector3(door * x, top, z1 - back)]
		if x < 0.0:
			e.reverse()
		k.quad(e[0], e[1], e[2], e[3], col)
		k.quad(e[3], e[2], e[1], e[0], col)
	for x: float in [1.0, -1.0]:
		var f := Vector3(x, 1, 1)
		for q in posts + 1:
			var u := float(q) / posts
			_pipe((mid[0] as Vector3).lerp(mid[1], u) * f, (over[0] as Vector3).lerp(over[1], u) * f, 0.045, col, true, 4)
	for u: float in [-0.33, 0.33]:
		_pipe(Vector3(mid[0].x * u, mid[0].y, mid[0].z), Vector3(over[0].x * u, over[0].y, over[0].z), 0.04, col, true, 4)
	k.quad(over[0] * FLIP, over[1] * FLIP, over[1], over[0], col)
	k.quad(over[0], over[1], over[1] * FLIP, over[0] * FLIP, col)
	k.at_box(Vector3(0, top + 0.05, (over[0].z + over[1].z) * 0.5 - 0.08), Vector3(wide * taper + 0.1, 0.06, (over[1].z - over[0].z) * 0.5 + 0.22), roof, Vector2(0.94, 0.95))
	if plain:
		_is(GLASS)
		k.quad(mid[1], mid[0], over[0], over[1], _pane)
		k.quad(mid[0] * FLIP, mid[1] * FLIP, over[1] * FLIP, over[0] * FLIP, _pane)
		k.quad(mid[0], mid[0] * FLIP, over[0] * FLIP, over[0], _pane)
		return
	g.quad(mid[1], mid[0], over[0], over[1], Color.WHITE)
	g.quad(mid[0] * FLIP, mid[1] * FLIP, over[1] * FLIP, over[0] * FLIP, Color.WHITE)
	g.quad(mid[0], mid[0] * FLIP, over[0] * FLIP, over[0], Color.WHITE)


## A screen of glass in front of whoever steers: its lower corner on the right, and how it
## goes on to the back.
func _screen(front: Vector3, side: Vector3, lean: Vector3, col: Color) -> void:
	const FLIP := Vector3(-1, 1, 1)
	var up := front + lean
	var back := side + Vector3(lean.x * 1.2, lean.y * 0.35, lean.z * 0.5)
	if not plain:
		for q: Array in [[front, front * FLIP, up * FLIP, up], [side, front, up, back], [front * FLIP, side * FLIP, back * FLIP, up * FLIP]]:
			g.quad(q[0], q[1], q[2], q[3], Color.WHITE)
	_is(FIXED)
	_pipe(up, up * FLIP, 0.018, col, true)
	_pipe(front, up, 0.018, col, true)
	_pipe(front * FLIP, up * FLIP, 0.018, col, true)
	_pipes_both([up, back], 0.018, col)


## A steering wheel, or the big one of a sailing boat, seen from behind.
func _helm(at: Vector3, r: float, tilt: float) -> void:
	if plain:
		return
	_is(FIXED)
	var b := Basis(Vector3.RIGHT, tilt)
	var last := Vector3.INF
	for s in 13:
		var a := TAU * s / 12.0
		var p := at + b * Vector3(cos(a) * r, sin(a) * r, 0)
		if last != Vector3.INF:
			_pipe(last, p, 0.017, _black if r < 0.3 else _steel)
		last = p
		if s % 4 == 0 and s < 12:
			_pipe(at, p, 0.012, _steel)


## An outboard engine: the cowling, the leg and the plate over its propeller. It is what
## steers the boat.
func _outboard(x: float, z: float, y: float, size: float, col: Color) -> void:
	_is(SWIVEL)
	k.tag = Vector2(x, z + 0.12 * size)
	var at := Vector3(x, y, z + 0.32 * size)
	k.at_box(at + Vector3(0, 0.52, 0.02) * size, Vector3(0.2, 0.26, 0.3) * size, col, Vector2(0.72, 0.8))
	k.at_box(at + Vector3(0, 0.2, 0.02) * size, Vector3(0.17, 0.07, 0.26) * size, col.lightened(0.25))
	k.at_box(at + Vector3(0, -0.24, 0.04) * size, Vector3(0.06, 0.4, 0.14) * size, col)
	k.at_box(at + Vector3(0, -0.52, 0.1) * size, Vector3(0.14, 0.015, 0.22) * size, col)
	_is(FIXED)
	k.tag = Vector2.ZERO
	k.at_box(Vector3(x, y + 0.02 * size, z + 0.05 * size), Vector3(0.13, 0.18, 0.09) * size, _steel.darkened(0.3))


## The lights every boat has at night: red to the left, green to the right, white behind.
func _lights(at: Vector3, behind: Vector3) -> void:
	_is(RED)
	k.at_box(at * Vector3(-1, 1, 1), Vector3(0.04, 0.05, 0.07), MeshKit.hex("a5221c"))
	_is(GREEN)
	k.at_box(at, Vector3(0.04, 0.05, 0.07), MeshKit.hex("1c8a4a"))
	_is(WHITE)
	k.at_box(behind, Vector3(0.05, 0.06, 0.05), MeshKit.hex("f2efe2"))
	_is(FIXED)


## A rail along the edge of the deck, on posts.
func _rail(z0: float, z1: float, high: float, step: float, inside := 0.08, r := 0.016) -> void:
	if plain:
		return
	_is(FIXED)
	var many := maxi(roundi((z1 - z0) / step), 1)
	var last := Vector3.INF
	for i in many + 1:
		var q := _rib(lerpf(z0, z1, float(i) / many))
		var foot := Vector3(maxf(q[1] - inside, 0.03), q[2], q[0])
		var top := foot + Vector3(0, high, 0)
		_pipes_both([foot, top], r, _steel)
		if last != Vector3.INF:
			_pipes_both([last, top], r, _steel)
		last = top


func _cushion(at: Vector3, half: Vector3, col: Color) -> void:
	_is(SOFT)
	k.at_box(at, half, col, Vector2(0.92, 0.92))
	_is(FIXED)


# ------------------------------------------------------------ the boats

func _sprat() -> void:
	_hull(_black, [[0.45, _black, false], [0.86, Color.WHITE, true], [1.0, _black, false]])
	_open(-0.52, 1.18, 0.24, 0.05, _black, _rubber, _rubber.lightened(0.12))
	_deck(-1.55, -0.52, Color.WHITE, 0.3, PAINT)
	_deck(1.18, 1.5, _rubber)
	_ridge([[-1.5, 0.07, 0.5, 0.03, 0.55], [-1.12, 0.33, 0.47, 0.17, 0.68], [-0.7, 0.42, 0.42, 0.2, 0.85], [-0.42, 0.34, 0.3, 0.14, 0.88], [-0.26, 0.28, 0.26, 0.12, 0.76]], Color.WHITE, _black, PAINT)
	_ridge([[-1.2, 0.18, 0.62, 0.1, 0.71], [-0.72, 0.21, 0.82, 0.12, 0.9]], _black, _white)
	_ridge([[-0.3, 0.2, 0.24, 0.11, 0.7], [0.02, 0.24, 0.24, 0.13, 0.61], [0.36, 0.25, 0.24, 0.15, 0.62], [0.48, 0.25, 0.24, 0.15, 0.67], [0.92, 0.24, 0.24, 0.15, 0.68], [1.12, 0.2, 0.26, 0.12, 0.6]], _black, _rubber.lightened(0.1), SOFT)
	_is(PAINT)
	_pair(Vector3(0.245, 0.4, 0.42), Vector3(0.012, 0.05, 0.5), Color.WHITE)
	_is(FIXED)
	_box(Vector3(0, 0.93, -0.5), Vector3(0.1, 0.06, 0.1), _black, Vector2(0.7, 0.7))
	_pipe(Vector3(0, 0.94, -0.46), Vector3(-0.38, 1.0, -0.36), 0.022, _black, true)
	_pipe(Vector3(0, 0.94, -0.46), Vector3(0.38, 1.0, -0.36), 0.022, _black, true)
	if not plain:
		_pair(Vector3(0.42, 0.86, -0.72), Vector3(0.07, 0.045, 0.02), _black)
		_pipes_both([Vector3(0.24, 0.72, -0.74), Vector3(0.4, 0.84, -0.72)], 0.014, _black)
		_pipe(Vector3(-0.1, 0.62, 1.12), Vector3(0.1, 0.62, 1.12), 0.018, _steel)
	_lights(Vector3(0.2, 0.7, -0.95), Vector3(0, 0.62, 1.2))


func _minnow() -> void:
	var metal := MeshKit.hex("c9ccc6")
	_hull(metal.darkened(0.25), [[0.9, Color.WHITE, true], [1.0, Color.WHITE, true]])
	_open(-1.95, 2.36, 0.1, 0.06, metal, metal.darkened(0.12), MeshKit.hex("8d9088"))
	_deck(-2.45, -1.95, metal.darkened(0.1), 0.0)
	_is(PAINT)
	for z: float in [-1.2, 0.38, 1.64]: # benches from side to side
		var w := _wide_at(z, 0.25) - 0.05
		k.at_box(Vector3(0, 0.255, z), Vector3(w, 0.155, 0.16), Color(0.86, 0.86, 0.86))
		_is(SOFT)
		k.at_box(Vector3(0, 0.425, z), Vector3(w * 0.9, 0.018, 0.17), MeshKit.hex("4a4d46"))
		_is(PAINT)
	_is(FIXED)
	if not plain:
		for z: float in [-0.5, 1.0]: # ribs along the sides
			_pair(Vector3(_wide_at(z, 0.3) - 0.07, 0.27, z), Vector3(0.015, 0.17, 0.03), metal.darkened(0.2))
		_box(Vector3(0.45, 0.22, 2.1), Vector3(0.16, 0.12, 0.13), MeshKit.hex("a5281f")) # the tank
		_box(Vector3(-0.35, 0.17, -0.6), Vector3(0.24, 0.08, 0.14), MeshKit.hex("2f5d3a"), Vector2(0.96, 0.9)) # a tackle box
		_pipe(Vector3(-0.72, 0.4, 1.4), Vector3(-0.6, 0.5, -1.7), 0.022, _teak) # an oar
		_box(Vector3(-0.59, 0.5, -1.85), Vector3(0.07, 0.012, 0.2), _teak)
		_pipe(Vector3(0.62, 0.3, 1.1), Vector3(0.66, 1.35, -1.0), 0.008, _black) # and a rod
	_outboard(0.0, 2.42, 0.42, 0.8, MeshKit.hex("23303f"))
	_is(SWIVEL)
	k.tag = Vector2(0, 2.52)
	k.at_box(Vector3(0, 0.68, 2.2), Vector3(0.025, 0.025, 0.34), _black)
	k.tag = Vector2.ZERO
	_lights(Vector3(0.3, 0.66, -2.3), Vector3(-0.7, 0.62, 2.3))


func _herring() -> void:
	_hull(MeshKit.hex("d8dad6"), [[1.0, MeshKit.hex("d8dad6"), false]])
	_open(-1.9, 2.7, 0.24, 0.02, _deck_grey, _deck_grey, MeshKit.hex("8f9491"))
	_deck(-2.85, -1.9, _deck_grey, 0.02)
	var line := PackedVector3Array([Vector3(0.98, 0.42, 3.12), Vector3(0.99, 0.42, 2.7), Vector3(1.0, 0.42, 0.0), Vector3(0.97, 0.46, -1.2), Vector3(0.8, 0.56, -2.1), Vector3(0.45, 0.7, -2.78), Vector3(0.0, 0.76, -3.0)])
	var wide := PackedFloat32Array([0.1, 0.25, 0.25, 0.25, 0.245, 0.235, 0.23])
	_hose(line, wide, Color.WHITE)
	var other := PackedVector3Array()
	for p in line:
		other.append(p * Vector3(-1, 1, 1))
	other.reverse()
	wide.reverse()
	_hose(other, wide, Color.WHITE)
	_is(FIXED)
	_pair(Vector3(1.25, 0.42, 0.7), Vector3(0.02, 0.05, 2.1), _black) # where it rubs
	# The console, and two seats one straddles.
	_ridge([[-0.42, 0.3, 0.24, 0.26, 1.0], [-0.1, 0.36, 0.24, 0.3, 1.2], [0.2, 0.34, 0.24, 0.28, 1.12]], _white, _black)
	_screen(Vector3(0.28, 1.12, -0.3), Vector3(0.3, 1.16, 0.0), Vector3(-0.03, 0.42, 0.16), _black)
	_helm(Vector3(0, 1.28, 0.2), 0.17, -0.5)
	for z: float in [0.72, 1.52]:
		_ridge([[z - 0.36, 0.17, 0.24, 0.13, 0.84], [z + 0.3, 0.2, 0.24, 0.16, 0.84]], _white, _black)
		_ridge([[z - 0.38, 0.16, 0.84, 0.13, 0.96], [z + 0.22, 0.2, 0.84, 0.17, 0.96], [z + 0.34, 0.2, 0.84, 0.16, 1.24]], _black, _rubber, SOFT)
	_is(FIXED)
	# The frame at the stern with its lights and aerials.
	_pipes_both([Vector3(0.8, 0.4, 2.3), Vector3(0.72, 1.9, 2.52), Vector3(0.0, 1.98, 2.55)], 0.032, _steel)
	_box(Vector3(0, 2.05, 2.55), Vector3(0.24, 0.07, 0.2), _white, Vector2(0.8, 0.8))
	_pipe(Vector3(-0.6, 1.92, 2.52), Vector3(-0.66, 3.2, 2.8), 0.01, _white)
	_pipe(Vector3(0.6, 1.92, 2.52), Vector3(0.66, 2.9, 2.75), 0.01, _white)
	if not plain:
		_pipes_both([Vector3(1.0, 0.68, -0.9), Vector3(1.0, 0.7, 0.9)], 0.014, _black)
	_outboard(0.0, 2.78, 0.42, 1.08, _black)
	_lights(Vector3(0.62, 1.98, 2.5), Vector3(0, 2.18, 2.55))


func _marlin() -> void:
	_hull(MeshKit.hex("c8ced0"), [[0.16, MeshKit.hex("1f3550"), false], [0.86, Color.WHITE, true], [0.93, _black, false], [1.0, _white, false]])
	_open(-3.35, 3.3, 0.42, 0.2, _white, MeshKit.hex("d6d8d2"), MeshKit.hex("c4c6be"))
	_deck(-4.2, -3.35, _white)
	_deck(3.3, 3.6, _white)
	# The cushions in the bow, the console with its screen, the seat behind it.
	_ridge([[-2.75, 0.62, 0.42, 0.55, 0.8], [-1.55, 0.92, 0.42, 0.85, 0.8]], _white, _white)
	_cushion(Vector3(0, 0.85, -2.1), Vector3(0.68, 0.05, 0.52), MeshKit.hex("e3ddcc"))
	_ridge([[-1.05, 0.4, 0.42, 0.34, 1.12], [-0.72, 0.48, 0.42, 0.42, 1.5], [-0.1, 0.48, 0.42, 0.44, 1.38]], _white, _black)
	_cushion(Vector3(0, 0.88, -1.12), Vector3(0.36, 0.07, 0.16), MeshKit.hex("e3ddcc"))
	_screen(Vector3(0.38, 1.46, -0.8), Vector3(0.44, 1.44, -0.35), Vector3(-0.04, 0.5, 0.2), _steel)
	_helm(Vector3(-0.36, 1.44, 0.06), 0.18, -0.7)
	_ridge([[0.86, 0.5, 0.42, 0.46, 1.16], [1.3, 0.5, 0.42, 0.46, 1.16]], _white, _white)
	_cushion(Vector3(0, 1.22, 1.08), Vector3(0.52, 0.06, 0.22), MeshKit.hex("e3ddcc"))
	_cushion(Vector3(0, 0.78, 3.08), Vector3(0.95, 0.06, 0.2), MeshKit.hex("e3ddcc"))
	# The roof on its four pipes.
	_is(FIXED)
	for z: float in [-0.85, 0.72]:
		_pipe(Vector3(0.62, 0.42, z), Vector3(0.72, 2.44, z + (0.25 if z < 0.0 else -0.02)), 0.028, _steel, true)
		_pipe(Vector3(-0.62, 0.42, z), Vector3(-0.72, 2.44, z + (0.25 if z < 0.0 else -0.02)), 0.028, _steel, true)
	_pipes_both([Vector3(0.7, 2.0, -0.7), Vector3(0.7, 2.0, 0.7)], 0.02, _steel)
	_is(PAINT)
	_box(Vector3(0, 2.49, 0.05), Vector3(0.98, 0.045, 1.25), Color.WHITE, Vector2(0.94, 0.95))
	_is(FIXED)
	_box(Vector3(0, 2.6, -0.35), Vector3(0.26, 0.08, 0.26), _white, Vector2(0.8, 0.8))
	if not plain:
		for x: float in [-0.7, -0.35, 0.35, 0.7]:
			_pipe(Vector3(x, 2.4, 1.28), Vector3(x * 1.05, 2.86, 1.5), 0.022, _steel)
		for x: float in [-1.0, 1.0]: # long rods to hold the lines out
			_pipe(Vector3(x * 0.9, 2.5, 0.1), Vector3(x * 1.5, 5.4, 2.5), 0.014, _steel)
	_rail(-4.05, -1.9, 0.2, 0.7, 0.1)
	_outboard(-0.38, 3.62, 0.78, 1.18, MeshKit.hex("d5d8d8"))
	_outboard(0.38, 3.62, 0.78, 1.18, MeshKit.hex("d5d8d8"))
	_lights(Vector3(0.36, 1.46, -3.85), Vector3(0, 2.74, -0.35))


func _barracuda() -> void:
	_hull(MeshKit.hex("23272b"), [[0.35, Color.WHITE, true], [0.55, _white, false], [0.66, _black, false], [1.0, Color.WHITE, true]])
	_deck(-5.8, 0.35, Color.WHITE, 0.14, PAINT)
	_open(0.35, 2.85, 0.24, 0.26, Color.WHITE, _white, _rubber.lightened(0.25), PAINT)
	_deck(2.85, 5.3, Color.WHITE, 0.05, PAINT)
	# A stripe along the deck, the hatch, the screen.
	_ridge([[-5.2, 0.1, 1.05, 0.06, 1.1], [-3.0, 0.3, 1.1, 0.24, 1.2], [-0.6, 0.42, 1.05, 0.36, 1.24], [0.3, 0.44, 1.0, 0.4, 1.14]], _white, _black)
	_screen(Vector3(0.72, 1.02, 0.0), Vector3(0.98, 0.94, 0.95), Vector3(-0.08, 0.3, 0.42), _black)
	_ridge([[0.42, 0.95, 0.24, 0.9, 0.96], [0.62, 0.95, 0.24, 0.9, 0.86]], _white, _black)
	_helm(Vector3(0.44, 0.96, 0.7), 0.16, -0.5)
	for x: float in [-0.44, 0.44]:
		_box(Vector3(x, 0.4, 1.22), Vector3(0.24, 0.17, 0.24), _white)
		_cushion(Vector3(x, 0.6, 1.18), Vector3(0.27, 0.05, 0.27), MeshKit.hex("d9dad6"))
		_cushion(Vector3(x, 0.94, 1.5), Vector3(0.27, 0.36, 0.08), MeshKit.hex("d9dad6"))
	_box(Vector3(0, 0.4, 2.35), Vector3(0.86, 0.17, 0.26), _white)
	_cushion(Vector3(0, 0.6, 2.3), Vector3(0.86, 0.05, 0.28), MeshKit.hex("d9dad6"))
	_cushion(Vector3(0, 0.92, 2.64), Vector3(0.86, 0.3, 0.08), MeshKit.hex("d9dad6"))
	_ridge([[2.95, 0.86, 0.86, 0.78, 1.1], [4.4, 0.8, 0.84, 0.7, 1.08], [5.0, 0.72, 0.82, 0.62, 0.9]], Color.WHITE, Color.WHITE, PAINT)
	_is(FIXED)
	if not plain:
		_pair(Vector3(0.42, 1.12, 3.7), Vector3(0.12, 0.025, 0.45), _black)
		_pair(Vector3(0.5, 0.42, 5.36), Vector3(0.09, 0.09, 0.08), _steel) # exhausts
		_pair(Vector3(0.8, 0.42, 5.36), Vector3(0.09, 0.09, 0.08), _steel)
	_box(Vector3(0, 0.12, 5.55), Vector3(1.0, 0.035, 0.25), _white)
	_is(SWIVEL)
	for x: float in [-0.42, 0.42]:
		k.tag = Vector2(x, 5.35)
		k.at_box(Vector3(x, -0.25, 5.62), Vector3(0.07, 0.34, 0.24), _black)
	k.tag = Vector2.ZERO
	_lights(Vector3(0.5, 1.02, -4.75), Vector3(0, 1.18, 4.0))


func _grouper() -> void:
	_hull(MeshKit.hex("24343f"), [[0.1, _white, false], [0.84, Color.WHITE, true], [0.9, _black, false], [1.0, _white, false]])
	_deck(-5.1, -1.6, _deck_grey)
	_open(-1.6, 4.55, 0.55, 0.16, _white, _white, _teak)
	_deck(4.55, 4.8, _white)
	_cabin(-3.75, -1.55, 1.12, 1.5, 2.0, 1.0, 0.0, 0.88, _white, [[0.1, 0.62, 0.3, 0.75]], [], FIXED, 0.72)
	_is(FIXED)
	_box(Vector3(0, 0.67, -0.15), Vector3(1.26, 0.11, 1.42), _teak) # the floor of the wheelhouse
	_wheelhouse(-1.62, 1.25, 1.42, 0.78, 1.9, 2.86, 0.55, 0.05, 0.9, 3, _white, _white)
	_ridge([[-1.42, 1.1, 0.78, 1.04, 1.86], [-0.95, 1.1, 0.78, 1.04, 1.6]], _white, _black)
	_helm(Vector3(0.62, 1.78, -0.84), 0.2, -0.45)
	_box(Vector3(-0.68, 1.0, -0.16), Vector3(0.3, 0.22, 0.26), _white)
	_cushion(Vector3(-0.68, 1.26, -0.18), Vector3(0.31, 0.05, 0.28), MeshKit.hex("29415c"))
	_cushion(Vector3(-0.68, 1.6, 0.12), Vector3(0.31, 0.3, 0.06), MeshKit.hex("29415c"))
	_box(Vector3(0, 0.76, 4.1), Vector3(1.3, 0.21, 0.28), _white)
	_cushion(Vector3(0, 1.0, 4.08), Vector3(1.3, 0.05, 0.3), MeshKit.hex("29415c"))
	_is(FIXED)
	_box(Vector3(0, 0.22, 5.0), Vector3(1.35, 0.04, 0.3), _teak)
	_pipe(Vector3(0, 2.95, 0.55), Vector3(0, 3.9, 0.7), 0.035, _white, true)
	_box(Vector3(0, 3.55, 0.62), Vector3(0.34, 0.06, 0.12), _white)
	_pipe(Vector3(0.95, 2.95, 0.9), Vector3(1.05, 4.8, 1.3), 0.01, _white)
	_rail(-4.95, -1.7, 0.62, 0.8, 0.1)
	if not plain:
		_pipes_both([Vector3(1.22, 2.98, -0.9), Vector3(1.22, 3.06, 0.6)], 0.016, _steel)
		for z: float in [2.0, 3.4]: # fenders
			_pair(Vector3(1.72, 0.72, z), Vector3(0.1, 0.26, 0.1), MeshKit.hex("2b4a6b"))
		_life_ring(Vector3(0.98, 1.95, 1.3), Vector3.BACK)
	_lights(Vector3(1.38, 2.72, -0.6), Vector3(0, 3.95, 0.7))


## A ring to throw to somebody in the water.
func _life_ring(at: Vector3, out: Vector3) -> void:
	_is(FIXED)
	var x := Vector3.UP.cross(out).normalized()
	for s in 10:
		var a := TAU * s / 10.0
		var b := TAU * (s + 1) / 10.0
		_pipe(at + (x * cos(a) + Vector3.UP * sin(a)) * 0.27, at + (x * cos(b) + Vector3.UP * sin(b)) * 0.27, 0.06, MeshKit.hex("e4561f") if s % 5 < 4 else _white)


func _halyard() -> void:
	_hull(MeshKit.hex("22344d"), [[0.08, _white, false], [0.18, Color.WHITE, true], [0.8, _white, false], [0.9, Color.WHITE, true], [1.0, _white, false]])
	# The keel with its weight, and the rudder.
	_is(FIXED)
	k.box(Transform3D(Basis.IDENTITY, Vector3(0, -1.05, 0.25)), Vector3(0.09, 0.65, 0.75), MeshKit.hex("22344d"), Vector2(1.0, 1.35))
	_box(Vector3(0, -1.66, 0.3), Vector3(0.17, 0.12, 0.95), MeshKit.hex("22344d"), Vector2(0.6, 0.85))
	_is(SWIVEL)
	k.tag = Vector2(0, 4.62)
	k.at_box(Vector3(0, -0.55, 4.8), Vector3(0.05, 0.75, 0.26), MeshKit.hex("22344d"))
	k.tag = Vector2.ZERO
	_deck(-5.4, 1.35, _white)
	_open(1.35, 4.95, 0.42, 0.52, _white, _white, _teak)
	_deck(4.95, 5.3, _white)
	_cabin(-2.9, 1.42, 0.98, 1.06, 1.56, 0.75, 0.0, 0.86, _white, [[0.08, 0.4, 0.28, 0.72], [0.47, 0.72, 0.28, 0.72]], [], FIXED, 0.62)
	_is(FIXED)
	for x: float in [-1.0, 1.0]: # benches on both sides
		_box(Vector3(x * 0.92, 0.61, 2.55), Vector3(0.26, 0.19, 1.15), _white)
		_box(Vector3(x * 0.92, 0.83, 2.55), Vector3(0.27, 0.025, 1.15), _teak)
	_box(Vector3(0, 0.98, 1.44), Vector3(0.36, 0.42, 0.02), _teak) # the way below
	_box(Vector3(0, 0.82, 3.78), Vector3(0.12, 0.4, 0.12), _white, Vector2(0.8, 0.8))
	_helm(Vector3(0, 1.22, 3.92), 0.46, -0.12)
	if not plain: # a spray hood over the way below
		var cloth := MeshKit.hex("2b4a6b")
		_is(SOFT)
		_ridge([[0.62, 0.72, 1.5, 0.6, 1.62], [0.95, 0.86, 1.5, 0.7, 2.04], [1.5, 0.88, 1.5, 0.72, 2.12]], cloth, cloth, SOFT)
	# The mast, the boom, and what holds them.
	var mast := Vector3(0, 1.4, -0.75)
	var top := Vector3(0, 14.6, -0.55)
	var boom := Vector3(0, 2.6, 3.55)
	_is(FIXED)
	_pipe(mast, top, 0.085, _steel, true)
	_pipe(Vector3(0, 2.55, -0.72), boom, 0.06, _steel, true)
	_pipe(mast.lerp(top, 0.52) + Vector3(-0.75, 0, 0.1), mast.lerp(top, 0.52) + Vector3(0.75, 0, 0.1), 0.025, _steel, true)
	_pipes_both([Vector3(1.6, 1.08, -0.35), mast.lerp(top, 0.52) + Vector3(0.75, 0, 0.1), top], 0.01, _steel)
	_pipe(top, Vector3(0, 1.1, 5.2), 0.01, _steel)
	_pipe(top, Vector3(0, 1.28, -5.3), 0.012, _steel)
	_rail(-5.2, 1.6, 0.6, 1.5, 0.08, 0.012) # and a gap in it to come aboard
	_rail(2.72, 5.2, 0.6, 1.3, 0.08, 0.012)
	if under_way:
		_sail(Vector3(0, 2.75, -0.62), Vector3(0, 2.75, 3.45), Vector3(0, 14.3, -0.5), Vector3(0, 14.3, -0.35), 0.75)
		_sail(Vector3(0, 1.75, -5.15), Vector3(0.15, 1.9, -0.95), Vector3(0, 13.4, -0.95), Vector3(0, 13.4, -0.9), 0.6)
	else: # furled: on the boom under its cover, and round the stay
		_is(PAINT)
		_hose([Vector3(0, 2.82, -0.55), Vector3(0, 2.8, 1.2), Vector3(0, 2.74, 3.4)], [0.2, 0.17, 0.1], Color.WHITE)
		_is(FIXED)
		_pipe(Vector3(0, 1.7, -5.17), Vector3(0, 13.2, -1.02), 0.07, _white, true)
	_lights(Vector3(0.28, 1.36, -4.95), Vector3(0, 1.7, 5.15))
	_is(WHITE)
	k.at_box(top + Vector3(0, 0.06, 0), Vector3(0.05, 0.06, 0.05), _white)


## A sail by its corners: at the mast or stay below, behind below, and above. It fills with
## the wind, to one side.
func _sail(front: Vector3, behind: Vector3, top: Vector3, top_back: Vector3, belly: float) -> void:
	var across := 3 if plain else 6
	var up := 4 if plain else 9
	var cloth := MeshKit.hex("eeeee8")
	var at := func(u: float, v: float) -> Array:
		var p := front.lerp(top, v).lerp(behind.lerp(top_back, v), u)
		if front.z > -2.0: # the edge behind stands out in a bow
			p.z += sin(PI * v) * u * 0.55
		return [p, sin(PI * minf(u * 1.15, 1.0)) * (1.0 - v * 0.75) * belly + u * (1.0 - v) * belly * 0.9]
	for i in across:
		for j in up:
			var c := [at.call(float(i) / across, float(j) / up), at.call((i + 1.0) / across, float(j) / up), at.call((i + 1.0) / across, (j + 1.0) / up), at.call(float(i) / across, (j + 1.0) / up)]
			var tags: Array[Vector2] = []
			var bent: Array[Vector3] = []
			for q: Array in c:
				tags.append(Vector2(SAIL, q[1]))
				bent.append(q[0] + Vector3(q[1], 0, 0))
			var tint := cloth.darkened(0.05 if j % 3 == 2 else 0.0)
			# Its light goes by how it stands in the wind.
			var n := (bent[1] - bent[0]).cross(bent[2] - bent[0]).normalized()
			for face: float in [1.0, -1.0]:
				var first := k.v.size()
				if face > 0.0:
					k.quad(c[0][0], c[1][0], c[2][0], c[3][0], tint, tags[0], tags[1], tags[2], tags[3])
				else:
					k.quad(c[3][0], c[2][0], c[1][0], c[0][0], tint, tags[3], tags[2], tags[1], tags[0])
				for m in 4:
					k.n[first + m] = n * face


func _haddock() -> void:
	_hull(_keel, [[0.12, _black, false], [0.8, Color.WHITE, true], [0.87, _white, false], [1.0, Color.WHITE, true]])
	_deck(-8.2, -7.5, _white)
	_open(-7.5, -5.0, 2.25, 0.14, _white, _white, MeshKit.hex("7a5a45"))
	_deck(-5.0, -0.9, _deck_grey)
	_open(-0.9, 7.7, 1.0, 0.16, _white, _white, MeshKit.hex("7a5a45"))
	_deck(7.7, 8.1, _white)
	# The house: below for the crew, above it the wheelhouse.
	_cabin(-4.4, -0.4, 1.95, 1.0, 2.3, 0.0, 0.0, 1.0, _white, [], [])
	_is(FIXED)
	_box(Vector3(0, 2.28, -2.75), Vector3(2.1, 0.05, 2.45), _deck_grey)
	_wheelhouse(-4.7, -1.5, 1.7, 2.3, 3.3, 4.25, -0.22, 0.0, 0.98, 3, _white, _white)
	_ridge([[-4.45, 1.4, 2.3, 1.34, 3.25], [-3.95, 1.4, 2.3, 1.34, 3.0]], _white, _black)
	_helm(Vector3(0.5, 3.32, -3.8), 0.26, -0.3)
	if not plain:
		_windows(Vector3(2.0, 1.0, -0.38), Vector3(-2.0, 1.0, -0.38), Vector3(-2.0, 2.3, -0.38), Vector3(2.0, 2.3, -0.38), [])
		_box(Vector3(0.7, 1.62, -0.38), Vector3(0.36, 0.6, 0.02), MeshKit.hex("7d3a26")) # the door
		_life_ring(Vector3(-1.1, 1.75, -0.33), Vector3.BACK)
		_life_ring(Vector3(1.72, 3.0, -2.2), Vector3.RIGHT)
		_pipes_both([Vector3(2.0, 2.3, -0.3), Vector3(2.0, 3.2, -0.3), Vector3(1.75, 3.2, -0.3)], 0.025, _white)
	# The mast with its boom, radar and lamps.
	var iron := MeshKit.hex("d8b23a")
	_pipe(Vector3(0, 4.3, -1.75), Vector3(0, 8.0, -1.75), 0.09, iron, true, 8)
	_pipe(Vector3(0, 4.7, -1.7), Vector3(0, 6.6, 3.6), 0.07, iron, true, 8)
	_pipe(Vector3(0, 7.8, -1.75), Vector3(0, 6.6, 3.6), 0.012, _black)
	_pipe(Vector3(0, 6.6, 3.6), Vector3(0, 2.2, 3.5), 0.012, _black)
	_pipes_both([Vector3(0.0, 7.6, -1.75), Vector3(2.4, 2.5, -1.0)], 0.012, _black)
	_box(Vector3(0, 4.6, -2.9), Vector3(0.3, 0.1, 0.3), _white, Vector2(0.8, 0.8))
	_box(Vector3(0, 4.86, -2.9), Vector3(0.75, 0.07, 0.09), _white)
	_box(Vector3(-0.9, 4.75, -2.1), Vector3(0.28, 0.3, 0.28), _black, Vector2(0.9, 0.9)) # the funnel
	_pipe(Vector3(1.2, 4.3, -2.0), Vector3(1.3, 7.2, -1.8), 0.014, _white)
	# On deck: the hatch over the hold, the drum with the net, the gallows it runs over.
	_box(Vector3(0, 1.2, 2.3), Vector3(0.95, 0.2, 0.85), _white)
	_box(Vector3(0, 1.43, 2.3), Vector3(1.0, 0.04, 0.9), MeshKit.hex("4d7f93"))
	var drum := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(1.25, 1.95, 5.3))
	k.column(drum, 0.62, 0.62, 2.5, 6 if plain else 12, MeshKit.hex("2f7f5a"))
	for x: float in [-1.3, 1.25]:
		k.column(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x + 0.06, 1.95, 5.3)), 0.92, 0.92, 0.06, 8 if plain else 14, iron)
		k.column(Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(x, 1.95, 5.3)), 0.92, 0.92, 0.06, 8 if plain else 14, iron)
		_box(Vector3(x, 1.4, 5.3), Vector3(0.08, 0.45, 0.4), iron)
	_pipe(Vector3(1.9, 1.7, 7.6), Vector3(1.6, 4.4, 7.7), 0.09, iron, true, 6)
	_pipe(Vector3(-1.9, 1.7, 7.6), Vector3(-1.6, 4.4, 7.7), 0.09, iron, true, 6)
	_pipe(Vector3(-1.6, 4.4, 7.7), Vector3(1.6, 4.4, 7.7), 0.09, iron, true, 6)
	if not plain:
		for q: Array in [[-1.7, 0.6, "c4552d"], [-1.75, 1.35, "3b6ea5"], [1.8, 3.4, "3b6ea5"], [1.75, 4.1, "c4552d"]]: # fish crates
			_box(Vector3(q[0], 1.17, q[1]), Vector3(0.4, 0.17, 0.3), MeshKit.hex(q[2]), Vector2(1.06, 1.06))
		for z: float in [-1.0, 1.6, 4.2]: # tires along the sides
			var x := _wide_at(z, 1.0)
			for s: float in [-1.0, 1.0]:
				k.column(Transform3D(Basis(Vector3.BACK, -s * PI * 0.5), Vector3(s * x, 0.95, z)), 0.42, 0.38, 0.18, 10, _black)
	_rail(-7.4, -5.3, 0.55, 0.7, 0.07, 0.02)
	if not plain: # a ladder on each side, for whoever comes out of the water
		for s in 2:
			var side := 1.0 if s == 0 else -1.0
			var z: float = Boarding.LADDER[s]
			var x := side * (_wide_at(z, 1.6) + 0.05)
			for q: float in [-0.2, 0.2]:
				_pipe(Vector3(x, -0.5, z + q), Vector3(x, 1.78, z + q), 0.02, _steel)
				_pipe(Vector3(x, 1.78, z + q), Vector3(x - side * 0.2, 1.8, z + q), 0.02, _steel)
			for r in 8:
				_pipe(Vector3(x, -0.4 + 0.29 * r, z - 0.2), Vector3(x, -0.4 + 0.29 * r, z + 0.2), 0.018, _teak)
	_lights(Vector3(1.78, 4.1, -4.1), Vector3(0, 8.08, -1.75))


func _meridian() -> void:
	_hull(MeshKit.hex("1f2f45"), [[0.08, _white, false], [0.12, _black, false], [0.92, Color.WHITE, true], [1.0, _white, false]])
	_deck(-13.5, -8.4, _white, 0.03)
	_deck(-8.4, 7.4, _white, 0.0)
	_open(7.4, 11.9, 1.9, 0.18, _white, _white, _teak)
	_deck(11.9, 12.2, _white)
	_is(FIXED)
	_box(Vector3(0, 0.42, 12.85), Vector3(2.6, 0.08, 0.68), _teak) # to swim from
	for s in 4: # stairs up from there, on both sides
		var top := 0.96 + 0.46 * s
		_pair(Vector3(2.35, (top + 0.34) * 0.5, 12.9 - 0.26 * s), Vector3(0.35, (top - 0.34) * 0.5, 0.135), _white)
		_pair(Vector3(2.35, top + 0.006, 12.9 - 0.26 * s), Vector3(0.3, 0.008, 0.11), _teak)
	# Windows in the hull.
	if not plain:
		for z: float in [-5.0, -3.0, -1.0, 1.0, 3.0]:
			for s: float in [-1.0, 1.0]:
				var a := Vector3(s * (_wide_at(z - 0.6, 1.35) + 0.03), 1.35, z - 0.6 * s)
				var b := Vector3(s * (_wide_at(z + 0.6, 1.35) + 0.03), 1.35, z + 0.6 * s)
				_is(GLASS)
				k.quad(b, a, Vector3(s * (_wide_at(a.z, 1.71) + 0.03), 1.71, a.z), Vector3(s * (_wide_at(b.z, 1.71) + 0.03), 1.71, b.z), _pane)
	# Two floors, the lower one with a band of dark glass, the upper one with the wheel.
	_cabin(-7.6, 7.4, 2.5, 2.4, 4.42, 2.4, 0.3, 0.94, _white, [[0.03, 0.42, 0.32, 0.82], [0.44, 0.8, 0.32, 0.82]], [[0.08, 0.92, 0.35, 0.85]], FIXED, 0.8)
	_is(FIXED)
	_box(Vector3(0, 4.48, 2.6), Vector3(2.62, 0.07, 7.6), _white) # the roof goes on over the afterdeck
	_pair(Vector3(2.3, 3.2, 9.7), Vector3(0.09, 1.25, 0.16), _white)
	_wheelhouse(-4.6, 0.6, 2.05, 4.55, 5.5, 6.4, 0.95, 0.5, 0.92, 3, _white, _white)
	_ridge([[-3.85, 1.6, 4.55, 1.5, 5.45], [-3.4, 1.6, 4.55, 1.5, 5.3]], _white, _black)
	_helm(Vector3(0.75, 5.58, -3.36), 0.2, -0.6)
	_box(Vector3(0, 5.0, -1.6), Vector3(1.2, 0.35, 0.3), MeshKit.hex("6d4a30"))
	_rail_at(PackedVector3Array([Vector3(2.45, 4.55, 0.8), Vector3(2.45, 4.55, 9.9), Vector3(0, 4.55, 9.95)]), 0.85, 1.6)
	if not plain: # up there one can lie in the sun
		_cushion(Vector3(0, 4.75, 3.2), Vector3(1.3, 0.2, 0.9), MeshKit.hex("e3ddcc"))
		_cushion(Vector3(-1.4, 4.75, 6.6), Vector3(0.4, 0.2, 1.0), MeshKit.hex("e3ddcc"))
		_cushion(Vector3(1.4, 4.75, 6.6), Vector3(0.4, 0.2, 1.0), MeshKit.hex("e3ddcc"))
	_box(Vector3(0, 2.1, 11.2), Vector3(2.1, 0.2, 0.4), _white)
	_cushion(Vector3(0, 2.33, 11.15), Vector3(2.1, 0.05, 0.42), MeshKit.hex("e3ddcc"))
	_cushion(Vector3(0, 2.62, 11.58), Vector3(2.1, 0.28, 0.07), MeshKit.hex("e3ddcc"))
	_box(Vector3(0, 2.35, 9.75), Vector3(0.75, 0.04, 0.45), _teak)
	_box(Vector3(0, 2.1, 9.75), Vector3(0.1, 0.22, 0.1), _steel)
	_is(GLASS)
	k.quad(Vector3(-1.5, 1.95, 7.42), Vector3(1.5, 1.95, 7.42), Vector3(1.45, 4.2, 7.12), Vector3(-1.45, 4.2, 7.12), _pane)
	_is(FIXED)
	# The arch with radar and domes.
	_cabin(-0.4, 0.9, 1.5, 6.5, 7.5, 0.7, 0.1, 0.75, _white, [], [])
	_pair(Vector3(0.7, 7.75, 0.6), Vector3(0.3, 0.27, 0.3), _white, Vector2(0.6, 0.6))
	_box(Vector3(0, 7.72, 0.2), Vector3(0.8, 0.06, 0.09), _white)
	_pipe(Vector3(0, 7.5, 0.6), Vector3(0, 9.2, 0.75), 0.04, _white, true)
	_rail(-13.2, -6.0, 0.75, 1.3, 0.12, 0.02)
	_lights(Vector3(1.95, 6.05, -3.6), Vector3(0, 9.26, 0.75))


func _rail_at(points: PackedVector3Array, high: float, step: float) -> void:
	if plain:
		return
	var up := Vector3(0, high, 0)
	for i in points.size() - 1:
		var many := maxi(roundi(points[i].distance_to(points[i + 1]) / step), 1)
		for q in many + (1 if i == points.size() - 2 else 0):
			var p := points[i].lerp(points[i + 1], float(q) / many)
			_pipes_both([p, p + up], 0.018, _steel)
		_pipes_both([points[i] + up, points[i + 1] + up], 0.02, _steel)
