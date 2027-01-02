class_name AirKit
extends RefCounted
## The planes and helicopters, each in two shapes: one for near by, with a cabin one can see
## into, and a plainer one for further off.
##
## A body is given as frames from the nose to the tail: how far back each is, half its width,
## how high it is below, above and where it is widest, and how square it is: 2 is round. All
## of it in metres, from the middle of it at the bottom of its wheels, and drawn after photos
## of planes of its kind. Where wings, wheels, rotors and seats are says AirDB, for they fly
## and stand on those as well.

## What a face belongs to, see air.gdshader.
enum { FIXED, PAINT, PANE, RED, GREEN, PROP, ROTOR, TAIL, LAMP, SOFT, METAL, PROP_FAR, ROTOR_FAR, TAIL_FAR, AILERON, FLAP, ELEVATOR, RUDDER, GEAR, BEACON, STEERS }
## And what one can see through, see canopy.gdshader.
enum { GLASS, PROP_DISC, ROTOR_DISC }

const FAR_FROM := 120.0 ## metres from which the plain shape will do, and more for a long one
const FLIP := Vector3(-1, 1, 1)
## Where the two hands of whoever flies it are, seen from their seat: at a wheel, or one on
## a stick and the other on the throttle.
const HANDS: Array[Array] = [
	[Vector3(-0.15, 0.4, -0.42), Vector3(0.15, 0.4, -0.42)], [Vector3(-0.27, 0.32, -0.34), Vector3(0.02, 0.26, -0.36)], [Vector3(-0.27, 0.28, -0.34), Vector3(0.02, 0.26, -0.36)],
	[Vector3(-0.16, 0.36, -0.42), Vector3(0.16, 0.36, -0.42)], [Vector3(-0.16, 0.36, -0.42), Vector3(0.16, 0.36, -0.42)], [Vector3(-0.17, 0.38, -0.42), Vector3(0.17, 0.38, -0.42)],
	[Vector3(-0.17, 0.36, -0.42), Vector3(0.17, 0.36, -0.42)],
	[Vector3(-0.27, 0.3, -0.36), Vector3(0.02, 0.28, -0.38)], [Vector3(-0.27, 0.05, -0.24), Vector3(0.02, 0.27, -0.38)], [Vector3(-0.235, 0.09, -0.24), Vector3(0.02, 0.27, -0.38)], [Vector3(-0.29, 0.05, -0.24), Vector3(0.02, 0.27, -0.38)], [Vector3(-0.29, 0.05, -0.24), Vector3(0.02, 0.27, -0.38)],
]

static var _near := {}
static var _far := {}

var k := MeshKit.new()
var g := MeshKit.new() ## windows one can see through, and the discs of propellers
var plain := false
var _m := 0

var _white := MeshKit.hex("ebeae4")
var _cream := MeshKit.hex("e6dcc2")
var _black := MeshKit.hex("1c1e21")
var _dark := MeshKit.hex("2a2e33")
var _grey := MeshKit.hex("8d9396")
var _light := MeshKit.hex("c3c8c9")
var _steel := MeshKit.hex("b4babd")
var _rubber := MeshKit.hex("232528")
var _inside := MeshKit.hex("6d6a64")
var _cloth := MeshKit.hex("4d5257")
var _pane := MeshKit.hex("14202a")


static func forget() -> void:
	_near.clear()
	_far.clear()


static func near(m: int) -> ArrayMesh:
	if not _near.has(m):
		_near[m] = AirKit.new()._make(m, false)
	return _near[m]


static func far(m: int) -> ArrayMesh:
	if not _far.has(m):
		_far[m] = AirKit.new()._make(m, true)
	return _far[m]


## Whether its wheels fold away once it flies.
static func folds(m: int) -> bool:
	return m in [CarDB.SHEARWATER, CarDB.PEREGRINE, CarDB.CONDOR, CarDB.GYRFALCON]


static func jet(m: int) -> bool:
	return m in [CarDB.PEREGRINE, CarDB.CONDOR, CarDB.GYRFALCON]


static func hands(m: int) -> Array:
	return HANDS[m - AirDB.FIRST]


func _make(m: int, p_plain: bool) -> ArrayMesh:
	plain = p_plain
	_m = m
	match m:
		CarDB.FINCH: _finch()
		CarDB.PTARMIGAN: _ptarmigan()
		CarDB.LOCUST: _locust()
		CarDB.SHEARWATER: _shearwater()
		CarDB.PEREGRINE: _peregrine()
		CarDB.PELICAN: _pelican()
		CarDB.CONDOR: _condor()
		CarDB.MAYFLY: _mayfly()
		CarDB.CRICKET: _cricket()
		CarDB.BUMBLEBEE: _bumblebee()
		CarDB.GYRFALCON: _gyrfalcon()
		CarDB.MANTIS: _mantis()
	var mesh := MeshKit.to_mesh(k.arrays(), Looks.material("air"))
	if not g.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, g.arrays())
		mesh.surface_set_material(1, Looks.material("canopy"))
	return mesh


# ------------------------------------------------------------ what they are made of

func _is(part: int, tinted := false, hinge := Vector2.ZERO) -> void:
	k.tag1 = Vector2(part, 1.0 if tinted else 0.0)
	k.tag = hinge


## A face whose corners each have their own direction, so that what is round looks round.
func _soft(to: MeshKit, p: Array[Vector3], n: Array[Vector3], col: Color, uv: Vector2, hinges := PackedVector2Array()) -> void:
	var at := to.v.size()
	for i in 4:
		to.v.append(p[i])
		to.n.append(n[i])
		to.c.append(col)
		to.uv.append(uv)
		to.uv2.append(hinges[i] if not hinges.is_empty() else Vector2.ZERO)
	to.idx.append_array(PackedInt32Array([at, at + 2, at + 1, at, at + 3, at + 2]))


## The points of a frame, from the middle below up its right side and down the left one.
## `levels` are the angles at which they are, in degrees from the bottom.
static func _ring(row: Array, levels: Array, cx: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := levels.size()
	var p: float = 2.0 / row[5]
	for j in n * 2 - 2:
		var a := deg_to_rad(levels[j] if j < n else levels[n * 2 - 2 - j])
		var c := cos(a)
		var y: float = row[4] - (row[4] - row[2]) * pow(c, p) if c > 0.0 else row[4] + (row[3] - row[4]) * pow(-c, p)
		out.append(Vector3(cx + row[1] * pow(maxf(sin(a), 0.0), p) * (1.0 if j < n else -1.0), y, row[0]))
	return out


## A body from frame to frame. `tint` says for a face between two frames and two levels what
## colour it has and whether that is the paint; `panes` which of them are windows, as frames
## and levels from and to; `cabin` between which frames one can look into it. A frame with a
## 1 at its end has an edge there.
func _body(rows: Array, levels: Array, tint: Callable, panes: Array = [], cabin := Vector2i(-1, -1), cx := 0.0, front := Color.TRANSPARENT, end := Color.TRANSPARENT) -> void:
	var rings: Array[PackedVector3Array] = []
	for row: Array in rows:
		rings.append(_ring(row, levels, cx))
	var half := levels.size() - 1
	var n := half * 2
	for i in rows.size() - 1:
		for s in n:
			var level := s if s < half else n - 1 - s
			var t := (s + 1) % n
			var p: Array[Vector3] = [rings[i][s], rings[i][t], rings[i + 1][t], rings[i + 1][s]]
			var normals: Array[Vector3] = []
			for c: Vector2i in [Vector2i(i, s), Vector2i(i, t), Vector2i(i + 1, t), Vector2i(i + 1, s)]:
				var fore := c.x if c.x == 0 or c.x == i and rows[c.x].size() > 6 else c.x - 1
				var aft := c.x if c.x == rows.size() - 1 or c.x == i + 1 and rows[c.x].size() > 6 else c.x + 1
				var ring := rings[c.x]
				var round_ := ring[(c.y + 1) % n] - ring[(c.y + n - 1) % n]
				var along := rings[aft][c.y] - rings[fore][c.y]
				normals.append(round_.cross(along).normalized())
			var is_pane := false
			for q: Array in panes:
				if i >= q[0] and i < q[1] and level >= q[2] and level < q[3]:
					is_pane = true
			if is_pane:
				if plain:
					_soft(k, p, normals, _pane, Vector2(PANE, 0))
				else:
					_soft(g, p, normals, Color.WHITE, Vector2(GLASS, 0))
				continue
			var what: Array = tint.call(i, level)
			_soft(k, p, normals, what[0], Vector2(PAINT, 1.0 if what[1] else 0.0))
			if not plain and i >= cabin.x and i < cabin.y:
				var mid := Vector3(cx, rows[i][4], 0)
				for c in 4:
					p[c] = Vector3(mid.x + (p[c].x - mid.x) * 0.97, mid.y + (p[c].y - mid.y) * 0.98, p[c].z)
					normals[c] = -normals[c]
				_soft(k, [p[3], p[2], p[1], p[0]], [normals[3], normals[2], normals[1], normals[0]], _inside, Vector2(SOFT, 0))
	for last in 2:
		var col := front if last == 0 else end
		_is(PAINT)
		if col.a == 0.0:
			var what: Array = tint.call(0 if last == 0 else rows.size() - 2, half / 2)
			col = what[0]
			_is(PAINT, what[1])
		var ring := rings[0 if last == 0 else -1]
		for s in range(1, n - 1):
			if last == 0:
				k.tri(ring[0], ring[s + 1], ring[s], col)
			else:
				k.tri(ring[0], ring[s], ring[s + 1], col)


## The same on both sides.
func _pods(rows: Array, levels: Array, tint: Callable, cx: float, front := Color.TRANSPARENT, end := Color.TRANSPARENT) -> void:
	for s: float in [-1.0, 1.0]:
		_body(rows, levels, tint, [], Vector2i(-1, -1), s * cx, front, end)


## How thick a wing is so far back from its front, as a share of the most.
static func _thick(t: float) -> float:
	return (0.2969 * sqrt(t) - 0.126 * t - 0.3516 * t * t + 0.2843 * t * t * t - 0.1036 * t * t * t * t) * 10.0


## A wing, a tailplane or a fin: for each of its ribs the front, the back, how thick it is,
## and what is between it and the next: the colour, whether that is the paint, and the part
## its back edge belongs to if that moves. `up` is the side that is bulged; `below` how much
## the other one is. What moves begins at `hinge`, a share of its depth.
func _foil(ribs: Array, up: Vector3, hinge := 0.74, below := 0.5, cap := true) -> void:
	var at: Array[float] = [0.0, 0.3, 1.0]
	if not plain:
		at = [0.0, 0.025, 0.12, 0.32, hinge, hinge + 0.012, 1.0]
	elif hinge < 0.7:
		at = [0.0, 0.3, hinge, 1.0]
	var fin := absf(up.x) > 0.5
	for i in ribs.size() - 1:
		var a: Array = ribs[i]
		var b: Array = ribs[i + 1]
		var span: Vector3 = b[0] - a[0]
		var flipped := (a[1] - a[0] as Vector3).cross(span).dot(up) < 0.0
		for side: float in [1.0, -1.0]:
			var bulge := up * side * (1.0 if side > 0.0 else below)
			for c in at.size() - 1:
				var p: Array[Vector3] = []
				var n: Array[Vector3] = []
				var turns := PackedVector2Array()
				for q: Array in [[a, c], [a, c + 1], [b, c + 1], [b, c]]:
					var rib: Array = q[0]
					var t: float = at[q[1]]
					var chord: Vector3 = rib[1] - rib[0]
					p.append(rib[0] + chord * t + bulge * rib[2] * 0.5 * _thick(t))
					var t0 := maxf(t - 0.02, 0.0)
					var t1 := minf(t + 0.02, 1.0)
					if t == 0.0:
						n.append((-chord.normalized() + bulge * 0.4).normalized())
					else:
						var slope: Vector3 = chord * (t1 - t0) + bulge * rib[2] * 0.5 * (_thick(t1) - _thick(t0))
						var out: Vector3 = slope.cross(span)
						n.append((out if out.dot(bulge) > 0.0 else -out).normalized())
					var h: Vector3 = rib[0] + chord * hinge
					turns.append(Vector2(h.x, h.z) if fin else Vector2(h.y, h.z))
				if flipped != (side < 0.0):
					p.reverse()
					n.reverse()
					turns.reverse()
				var part: int = a[5] if a.size() > 5 and at[c] >= hinge else PAINT
				_soft(k, p, n, a[3], Vector2(part, 1.0 if a[4] else 0.0), turns)
	if cap:
		var l: Array = ribs[-1]
		var f: Array = ribs[-2]
		_is(PAINT, f[4])
		var chord: Vector3 = l[1] - l[0]
		var tops: Array[Vector3] = []
		var lows: Array[Vector3] = []
		for t: float in ([0.0, 0.12, 0.4, 1.0] if not plain else [0.0, 0.35, 1.0]):
			tops.append(l[0] + chord * t + up * l[2] * 0.5 * _thick(t))
			lows.append(l[0] + chord * t - up * l[2] * 0.5 * below * _thick(t))
		var way: Vector3 = l[0] - f[0]
		for i in tops.size() - 1:
			var p: Array[Vector3] = [lows[i], lows[i + 1], tops[i + 1], tops[i]]
			if (p[1] - p[0]).cross(p[2] - p[0]).dot(way) < 0.0:
				p.reverse()
			k.quad(p[0], p[1], p[2], p[3], f[3])


## Both wings of one that is the same on either side.
func _foils(ribs: Array, up := Vector3.UP, hinge := 0.74, below := 0.5) -> void:
	_foil(ribs, up, hinge, below)
	var other: Array = []
	for r: Array in ribs:
		var c := r.duplicate()
		c[0] = r[0] * FLIP
		c[1] = r[1] * FLIP
		other.append(c)
	_foil(other, up * FLIP, hinge, below)


## The wings that AirDB has for it, with what is in between: how far out each rib is, how
## thick, its colour, whether that is the paint, and what moves at its back.
func _wings(from: float, ribs: Array) -> void:
	var w: Array = AirDB.WINGS[_m - AirDB.FIRST]
	var out: Array = []
	for r: Array in ribs:
		var x := maxf(r[0], from)
		var t: float = x / w[1]
		var y: float = w[0] + w[2] * t
		out.append([Vector3(x, y, lerpf(w[3], w[5], t)), Vector3(x, y - 0.02, lerpf(w[4], w[6], t))] + r.slice(1))
	_foils(out)


func _pipe(a: Vector3, b: Vector3, r: float, col: Color, always := false, sides := 6) -> void:
	if plain and not always:
		return
	var way := b - a
	var up := way.normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	k.column(Transform3D(Basis(x, up, x.cross(up)), a), r, r, way.length(), 3 if plain else sides, col, r > 0.05)


func _pipes(points: Array, r: float, col: Color, always := false) -> void:
	for s: Vector3 in [Vector3.ONE, FLIP]:
		for i in points.size() - 1:
			_pipe(points[i] * s, points[i + 1] * s, r, col, always)


## A strut that is flat like a wing, on both sides.
func _strut(a: Vector3, b: Vector3, deep: float, col: Color, tinted := false) -> void:
	var back := Vector3(0, 0, deep * 0.5)
	var up := Vector3.UP if absf(b.x - a.x) > absf(b.y - a.y) else Vector3.RIGHT
	var ribs := [[a - back, a + back, deep * 0.35, col, tinted], [b - back, b + back, deep * 0.35, col, tinted]]
	for s: Vector3 in [Vector3.ONE, FLIP]:
		var c := ribs.duplicate(true)
		for r: Array in c:
			r[0] *= s
			r[1] *= s
		_foil(c, up * s, 0.74, 1.0, false)


## A wheel, by the middle of it. What it folds away about comes first.
func _wheel(at: Vector3, r: float, half: float, rim: Color) -> void:
	var lies := Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK)
	var sides := 6 if plain else 14
	k.column(Transform3D(lies, at + Vector3(half, 0, 0)), r, r, half * 2.0, sides, _rubber)
	var back := Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK)
	k.column(Transform3D(back, at - Vector3(half, 0, 0)), r, r, half * 2.0, sides, _rubber)
	if not plain:
		k.column(Transform3D(lies, at - Vector3(half - 0.01, 0, 0)), r * 0.52, r * 0.45, 0.025, 10, rim)
		k.column(Transform3D(back, at + Vector3(half - 0.01, 0, 0)), r * 0.52, r * 0.45, 0.025, 10, rim)


## One where AirDB has a foot, with its leg up to `hub`; `folds_to` is 1 if that is forward.
func _leg(foot: int, hub: Vector3, r: float, half: float, thick: float, part := FIXED, folds_to := 0, twin := 0.0) -> void:
	var at: Vector3 = AirDB.FEET[_m - AirDB.FIRST][foot] + Vector3(0, r, 0)
	k.tag1 = Vector2(part, folds_to if part == GEAR else 0)
	k.tag = Vector2(hub.y, hub.z) if part == GEAR else Vector2(at.x, at.z)
	if twin > 0.0:
		_wheel(at + Vector3(twin, 0, 0), r, half, _light)
		_wheel(at - Vector3(twin, 0, 0), r, half, _light)
		_pipe(at - Vector3(twin, 0, 0), at + Vector3(twin, 0, 0), thick * 0.8, _grey)
		_pipe(hub, at, thick, _light, true)
	elif absf(at.x) < 0.01 and part != FIXED: # a fork
		_wheel(at, r, half, _light)
		var top := at + Vector3(0, r + 0.06, 0)
		_pipe(hub, top, thick, _light, true)
		for s: float in [-1.0, 1.0]:
			_pipe(top + Vector3(s * (half + 0.025), 0, 0), at + Vector3(s * (half + 0.025), 0, 0), thick * 0.55, _light)
		_pipe(top - Vector3(half + 0.05, 0, 0), top + Vector3(half + 0.05, 0, 0), thick * 0.6, _light)
	else:
		_wheel(at, r, half, _light)
		var side := at - Vector3(signf(at.x) * (half + 0.02), 0, 0)
		_pipe(hub, side, thick, _light, true)


## A propeller: where its hub is, how long its blades are and how many of them. Behind it
## the disc that one sees once it is quick.
func _prop(hub: Vector3, r: float, blades: int, cone: float, col: Color, tinted := false, wide := 0.075) -> void:
	_is(PROP_FAR if plain else PROP, false, Vector2(hub.x, hub.y))
	for i in blades:
		var a := TAU * i / blades + 0.5
		var out := Vector3(cos(a), sin(a), 0)
		var across := Vector3(-sin(a), cos(a), 0)
		var row: Array[Vector3] = []
		for q: Array in [[0.12, 0.7, 0.9], [0.5, 1.0, 0.5], [0.96, 0.6, 0.25]]:
			var edge: Vector3 = (across * cos(q[2]) + Vector3(0, 0, 1) * sin(q[2])) * wide * q[1] * maxf(r, 0.9)
			row.append(hub + out * r * q[0] - edge)
			row.append(hub + out * r * q[0] + edge)
		for j: int in [0, 2]:
			var tip := _black if j == 0 else _dark
			k.quad(row[j], row[j + 1], row[j + 3], row[j + 2], tip)
			k.quad(row[j + 2], row[j + 3], row[j + 1], row[j], tip)
	_is(PAINT if tinted else METAL, tinted)
	k.column(Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), hub + Vector3(0, 0, 0.06)), cone, 0.0, cone * 1.9, 5 if plain else 12, col)
	if not plain:
		_disc(hub, Vector3.RIGHT, Vector3.UP, r, PROP_DISC)


func _disc(hub: Vector3, x: Vector3, y: Vector3, r: float, part: int) -> void:
	var at := g.v.size()
	var n := x.cross(y)
	for i in 25:
		var a := TAU * i / 24.0
		var flat := Vector2(cos(a), sin(a)) if i < 24 else Vector2.ZERO
		g.v.append(hub + (x * flat.x + y * flat.y) * r)
		g.n.append(n)
		g.c.append(Color.WHITE)
		g.uv.append(Vector2(part, 0))
		g.uv2.append(flat)
	for i in 24:
		g.idx.append_array(PackedInt32Array([at + 24, at + (i + 1) % 24, at + i]))


## The rotor of a helicopter with its mast, and the one at its tail. Large ones have four blades.
func _rotors(from: float, chord: float, tail: Vector3, tail_r: float, blades := 2) -> void:
	var size: Vector2 = AirDB.ROTOR[_m - AirDB.FIRST]
	var hub := Vector3(0, size.x, -CarDB.AHEAD[_m])
	_is(METAL)
	_pipe(Vector3(0, from, hub.z), hub + Vector3(0, 0.06, 0), 0.055 + chord * 0.05, _grey, true, 8)
	_is(ROTOR_FAR if plain else ROTOR, false, Vector2(0, hub.z))
	for b in blades:
		var turn := Basis(Vector3.UP, TAU * b / blades)
		var root := hub + turn * Vector3(0, 0.03, 0.35)
		var tip := hub + turn * Vector3(0, -0.02 * size.y, size.y)
		var half := turn * Vector3(chord * 0.5, 0, 0)
		var up := Vector3(0, chord * 0.07, 0)
		var most := root.lerp(tip, 0.94)
		for q: Array in [[root, most, _dark], [most, tip, MeshKit.hex("d9a62b")]]:
			k.quad(q[0] - half + up, q[0] + half + up, q[1] + half + up, q[1] - half + up, q[2])
			k.quad(q[1] - half - up, q[1] + half - up, q[0] + half - up, q[0] - half - up, q[2])
	if not plain: # what holds them, which one goes on seeing
		_is(ROTOR_FAR, false, Vector2(0, hub.z))
		for b in blades / 2:
			k.box(Transform3D(Basis(Vector3.UP, TAU * b / blades), hub + Vector3(0, 0.02, 0)), Vector3(chord * 0.32, 0.05, 0.42), _grey, Vector2(0.7, 0.9))
		k.at_box(hub + Vector3(0, 0.1, 0), Vector3(0.09, 0.06, 0.09), _dark, Vector2(0.6, 0.6))
		_is(METAL)
		k.column(Transform3D(Basis.IDENTITY, hub - Vector3(0, 0.22, 0)), 0.13, 0.13, 0.05, 10, _steel)
		_disc(hub + Vector3(0, 0.03, 0), Vector3.RIGHT, Vector3.FORWARD, size.y, ROTOR_DISC)
	_is(TAIL_FAR if plain else TAIL, false, Vector2(tail.y, tail.z))
	for b in blades:
		var turn := Basis(Vector3.RIGHT, TAU * b / blades)
		var c := turn * Vector3(0, 0, chord * 0.26)
		var tip := tail + turn * Vector3(0, tail_r, 0)
		k.quad(tail - c, tail + c, tip + c, tip - c, _dark)
		k.quad(tip - c, tip + c, tail + c, tail - c, _dark)
	if not plain:
		_is(METAL)
		_pipe(Vector3(0, tail.y, tail.z), tail, 0.045, _grey)
		_disc(tail, Vector3.BACK, Vector3.UP, tail_r, PROP_DISC)


## What a helicopter stands on: two tubes, and two bows that hold them.
func _skids(front: float, back: float, belly: float, wide: float, col: Color) -> void:
	_is(PAINT)
	var feet: Array = AirDB.FEET[_m - AirDB.FIRST]
	var x: float = feet[1].x
	_pipes([Vector3(x, 0.27, front - 0.42), Vector3(x, 0.09, front - 0.16), Vector3(x, 0.045, front + 0.1), Vector3(x, 0.045, back)], 0.045, col, true)
	for z: float in [feet[0].z + 0.15, feet[2].z]:
		_pipes([Vector3(x, 0.06, z), Vector3(x * 0.9, 0.24, z), Vector3(wide, belly, z)], 0.04, col, true)


func _seat(at: Vector3, high := 0.62) -> void:
	if plain:
		return
	_is(SOFT)
	k.at_box(at + Vector3(0, -0.07, -0.04), Vector3(0.23, 0.07, 0.24), _cloth, Vector2(0.94, 0.94))
	k.at_box(at + Vector3(0, -0.2, 0.0), Vector3(0.11, 0.07, 0.17), _black)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.16), at + Vector3(0, high * 0.5, 0.24)), Vector3(0.22, high * 0.5, 0.05), _cloth, Vector2(0.86, 0.8))


## The seats of all, what is in front of them, and what the pilot has in their hands.
func _cockpit(panel: Vector3, half: Vector2, col := Color("23262a")) -> void:
	if plain:
		return
	var i := _m - AirDB.FIRST
	for seat: Vector3 in AirDB.SEATS[i]:
		_seat(seat)
	_is(SOFT)
	k.at_box(panel, Vector3(half.x, half.y, 0.1), col, Vector2(0.92, 1.3))
	_is(METAL)
	var glow := MeshKit.hex("7d99a3")
	for q in 6: # its dials
		var x := lerpf(-half.x * 0.78, half.x * 0.78, q / 5.0)
		k.at_box(panel + Vector3(x, half.y * (0.25 if q % 2 == 0 else -0.3), 0.1), Vector3(0.05, 0.05, 0.006), glow if q % 3 != 1 else _black)
	_is(FIXED)
	var hold: Array = HANDS[i]
	for one in (2 if AirDB.SEATS[i].size() > 2 else 1):
		var from: Vector3 = AirDB.SEATS[i][one]
		var l: Vector3 = from + hold[0]
		var r: Vector3 = from + hold[1]
		if absf(hold[0].y - hold[1].y) < 0.01: # a wheel
			for h: Vector3 in [l, r]:
				k.at_box(h, Vector3(0.018, 0.075, 0.018), _black)
			k.at_box((l + r) * 0.5 - Vector3(0, 0.03, 0.01), Vector3((r.x - l.x) * 0.5, 0.02, 0.016), _black)
			_pipe((l + r) * 0.5 - Vector3(0, 0.03, 0), Vector3((l.x + r.x) * 0.5, l.y - 0.06, panel.z), 0.018, _grey)
		else:
			_pipe(Vector3(r.x, from.y - (0.31 if _m == CarDB.CRICKET else 0.4), r.z - 0.02), r + Vector3(0, 0.05, 0), 0.016, _black)
			_pipe(l + Vector3(0, -0.12, 0.2), l + Vector3(0, 0.02, -0.03), 0.018, _black)


## Red on the left, green on the right, white at the tail, and a red one that flashes.
func _lights(tip: Vector3, tail: Vector3, top: Vector3) -> void:
	var half := Vector3(0.03, 0.03, 0.06) * (1.0 if tip.x < 10.0 else 2.0)
	_is(RED)
	k.at_box(tip * FLIP, half, MeshKit.hex("c23a30"))
	_is(GREEN)
	k.at_box(tip, half, MeshKit.hex("3aa860"))
	_is(LAMP)
	k.at_box(tail, half, _white)
	_is(BEACON)
	k.at_box(top, half * 1.2, MeshKit.hex("b8352c"))


## Small windows in the side of a body, each by its middle: they lie on it. `corner` is how
## much narrower they are above and below.
func _ports(rows: Array, zs: Array, y: float, half: Vector2, corner := 0.55) -> void:
	_is(PANE)
	for z: float in zs:
		var lines: Array[Vector3] = []
		for q: Array in [[-1.0, corner], [-0.4, 1.0], [0.4, 1.0], [1.0, corner]]:
			var high: float = y + half.y * q[0]
			for s: float in [1.0, -1.0]:
				var at: float = z + half.x * q[1] * s
				lines.append(Vector3(_side_at(rows, at, high) + 0.014, high, at))
		for i: int in [0, 2, 4]:
			k.quad(lines[i], lines[i + 1], lines[i + 3], lines[i + 2], _pane)
			k.quad(lines[i + 2] * FLIP, lines[i + 3] * FLIP, lines[i + 1] * FLIP, lines[i] * FLIP, _pane)


## A thin line along the skin, through places that are given by how far back and how high.
func _seam(rows: Array, points: PackedVector2Array, wide: float, col: Color) -> void:
	_is(PAINT)
	for i in points.size() - 1:
		var way := (points[i + 1] - points[i]).normalized() * wide * 0.5
		var across := Vector2(-way.y, way.x)
		var p: Array[Vector3] = []
		for q: Vector2 in [points[i] - way + across, points[i] - way - across, points[i + 1] + way - across, points[i + 1] + way + across]:
			p.append(Vector3(_side_at(rows, q.x, q.y) + 0.014, q.y, q.x))
		if (p[1] - p[0]).cross(p[2] - p[0]).x < 0.0:
			p.reverse()
		k.quad(p[0], p[1], p[2], p[3], col)
		k.quad(p[3] * FLIP, p[2] * FLIP, p[1] * FLIP, p[0] * FLIP, col)


## How wide a body is at that place and height.
static func _side_at(rows: Array, z: float, y: float) -> float:
	var i := 0
	while i < rows.size() - 2 and rows[i + 1][0] < z:
		i += 1
	var t := clampf((z - rows[i][0]) / maxf(rows[i + 1][0] - rows[i][0], 0.001), 0.0, 1.0)
	var out := 0.0
	for q: Array in [[rows[i], 1.0 - t], [rows[i + 1], t]]:
		var row: Array = q[0]
		var c: float = (y - row[4]) / ((row[3] - row[4]) if y > row[4] else (row[4] - row[2]))
		out += row[1] * pow(maxf(1.0 - pow(minf(absf(c), 1.0), row[5]), 0.0), 1.0 / row[5]) * q[1]
	return out


# ------------------------------------------------------------ the planes

## A light plane with its wing on top and four seats.
func _finch() -> void:
	var rows := [[-3.92, 0.3, 1.12, 1.56, 1.34, 2.3], [-3.8, 0.42, 0.98, 1.64, 1.34, 2.5], [-3.45, 0.49, 0.84, 1.7, 1.34, 2.7], [-2.95, 0.53, 0.72, 1.74, 1.36, 3.0],
			[-2.45, 0.55, 0.66, 1.78, 1.44, 3.2, 1], [-1.86, 0.555, 0.63, 2.2, 1.44, 3.4], [-1.79, 0.555, 0.63, 2.2, 1.44, 3.4], [-0.98, 0.555, 0.62, 2.2, 1.44, 3.4], [-0.9, 0.555, 0.62, 2.2, 1.44, 3.4],
			[-0.28, 0.54, 0.64, 2.2, 1.44, 3.4], [-0.2, 0.53, 0.65, 2.18, 1.44, 3.4], [0.45, 0.42, 0.74, 1.82, 1.42, 3.0, 1], [1.6, 0.28, 0.95, 1.74, 1.42, 2.6], [2.9, 0.15, 1.14, 1.66, 1.44, 2.4], [3.75, 0.05, 1.32, 1.6, 1.46, 2.2]]
	var levels := [0, 38, 64, 78, 86, 97, 122, 145, 164, 180] if not plain else [0, 45, 78, 97, 145, 180]
	var stripe := func(_i: int, s: int) -> Array:
		if plain:
			return [Color.WHITE, true] if s == 2 else [_white, false]
		return [Color.WHITE, true] if s == 3 else [_white, false]
	var glass := [[4, 5, 5, 9], [6, 7, 5, 7], [8, 9, 5, 7], [10, 11, 5, 9]] if not plain else [[4, 5, 3, 5], [6, 7, 3, 4], [8, 9, 3, 4], [10, 11, 3, 5]]
	_body(rows, levels, stripe, glass, Vector2i(3, 12), 0.0, _dark, _white)
	_wings(0.3, [[0.3, 0.24, _white, false], [0.62, 0.24, _white, false, FLAP], [2.65, 0.24, _white, false, AILERON], [5.1, 0.17, _white, false], [5.44, 0.12, _white, false], [5.5, 0.04, _white, false]])
	_strut(Vector3(0.52, 0.76, -1.45), Vector3(2.62, 2.1, -1.55), 0.15, _white)
	_foils([[Vector3(0.05, 1.5, 2.82), Vector3(0.05, 1.5, 3.86), 0.1, _white, false, ELEVATOR], [Vector3(1.6, 1.5, 3.08), Vector3(1.6, 1.5, 3.82), 0.07, _white, false], [Vector3(1.72, 1.5, 3.25), Vector3(1.72, 1.5, 3.78), 0.03, _white, false]], Vector3.UP, 0.58, 1.0)
	_foil([[Vector3(0, 1.34, 2.3), Vector3(0, 1.34, 3.82), 0.09, _white, false, RUDDER], [Vector3(0, 1.72, 2.66), Vector3(0, 1.72, 3.86), 0.1, Color.WHITE, true, RUDDER], [Vector3(0, 2.3, 3.16), Vector3(0, 2.3, 4.0), 0.08, _white, false, RUDDER], [Vector3(0, 2.72, 3.52), Vector3(0, 2.72, 4.12), 0.06, _white, false]], Vector3.RIGHT, 0.6, 1.0)
	_foil([[Vector3(0, 1.6, 1.3), Vector3(0, 1.6, 2.9), 0.03, _white, false], [Vector3(0, 1.98, 2.86), Vector3(0, 1.98, 2.96), 0.02, _white, false]], Vector3.RIGHT, 0.74, 1.0, false)
	_leg(0, Vector3(0, 0.95, -3.0), 0.19, 0.065, 0.035, STEERS)
	_leg(1, Vector3(-0.36, 0.7, -1.3), 0.22, 0.075, 0.035)
	_leg(2, Vector3(0.36, 0.7, -1.3), 0.22, 0.075, 0.035)
	_prop(Vector3(0, 1.36, -3.98), 0.95, 2, 0.15, _white)
	if not plain:
		_is(FIXED)
		for s: float in [-0.23, 0.23]: # where the air goes in
			k.at_box(Vector3(s, 1.42, -3.92), Vector3(0.1, 0.07, 0.02), _black)
		_pipe(Vector3(0.2, 0.74, -2.9), Vector3(0.2, 0.56, -2.75), 0.035, _grey)
	_cockpit(Vector3(0, 1.45, -2.1), Vector2(0.46, 0.15))
	_lights(Vector3(5.5, 2.29, -1.6), Vector3(0, 2.3, 4.02), Vector3(0, 2.75, 3.85))
	_is(LAMP)
	k.at_box(Vector3(0, 1.08, -3.86), Vector3(0.09, 0.05, 0.03), _white)


## A bush plane: two seats one behind the other, big tyres, and its small wheel at the back.
func _ptarmigan() -> void:
	var rows := [[-3.08, 0.26, 0.98, 1.34, 1.16, 2.3], [-2.96, 0.34, 0.85, 1.42, 1.15, 2.5], [-2.5, 0.375, 0.76, 1.48, 1.15, 2.8], [-2.02, 0.385, 0.71, 1.52, 1.2, 3.0, 1],
			[-1.52, 0.39, 0.69, 2.2, 1.25, 3.2], [-1.45, 0.39, 0.69, 2.2, 1.25, 3.2], [-0.62, 0.39, 0.69, 2.2, 1.25, 3.2], [-0.56, 0.39, 0.69, 2.2, 1.25, 3.2], [0.2, 0.385, 0.71, 2.2, 1.25, 3.2],
			[0.27, 0.38, 0.72, 2.17, 1.25, 3.2], [0.95, 0.32, 0.82, 1.9, 1.27, 3.0], [2.0, 0.21, 1.06, 1.74, 1.36, 2.8], [3.1, 0.09, 1.36, 1.62, 1.5, 2.4], [3.3, 0.03, 1.42, 1.58, 1.5, 2.2]]
	var levels := [0, 35, 60, 78, 88, 99, 122, 145, 164, 180] if not plain else [0, 45, 78, 99, 145, 180]
	var coat := func(i: int, s: int) -> Array:
		return [_black, false] if not plain and s == 4 and i > 0 and i < 13 else [Color.WHITE, true]
	var glass := [[3, 4, 5, 9], [5, 6, 5, 8], [7, 8, 5, 8], [9, 10, 5, 7]] if not plain else [[3, 4, 3, 5], [5, 6, 3, 4], [7, 8, 3, 4]]
	_body(rows, levels, coat, glass, Vector2i(2, 11), 0.0, _black)
	_wings(0.0, [[0.0, 0.2, Color.WHITE, true], [0.45, 0.2, Color.WHITE, true, FLAP], [2.6, 0.2, Color.WHITE, true, AILERON], [4.9, 0.19, Color.WHITE, true], [5.25, 0.14, Color.WHITE, true], [5.38, 0.04, Color.WHITE, true]])
	_strut(Vector3(0.38, 0.74, -1.5), Vector3(2.55, 2.1, -1.62), 0.09, Color.WHITE, true)
	_strut(Vector3(0.38, 0.74, -1.46), Vector3(2.55, 2.1, -0.8), 0.09, Color.WHITE, true)
	_foils([[Vector3(0.04, 1.58, 2.35), Vector3(0.04, 1.58, 3.38), 0.05, Color.WHITE, true, ELEVATOR], [Vector3(1.05, 1.58, 2.6), Vector3(1.05, 1.58, 3.36), 0.05, Color.WHITE, true, ELEVATOR], [Vector3(1.45, 1.58, 2.86), Vector3(1.45, 1.58, 3.2), 0.03, Color.WHITE, true]], Vector3.UP, 0.55, 1.0)
	_foil([[Vector3(0, 1.4, 2.95), Vector3(0, 1.4, 3.42), 0.05, Color.WHITE, true, RUDDER], [Vector3(0, 1.62, 2.5), Vector3(0, 1.62, 3.54), 0.05, Color.WHITE, true, RUDDER], [Vector3(0, 2.05, 2.74), Vector3(0, 2.05, 3.58), 0.05, Color.WHITE, true, RUDDER], [Vector3(0, 2.4, 2.98), Vector3(0, 2.4, 3.46), 0.04, Color.WHITE, true, RUDDER], [Vector3(0, 2.52, 3.14), Vector3(0, 2.52, 3.32), 0.02, Color.WHITE, true]], Vector3.RIGHT, 0.55, 1.0)
	for f: int in [0, 1]:
		var s := -1.0 if f == 0 else 1.0
		_leg(f, Vector3(s * 0.3, 0.74, -2.0), 0.36, 0.14, 0.03)
		_is(PAINT, true)
		_pipe(Vector3(s * 0.3, 0.72, -1.3), Vector3(s * 0.74, 0.36, -1.9), 0.028, Color.WHITE, true)
		_pipe(Vector3(s * 0.74, 0.38, -1.92), Vector3(-s * 0.1, 0.62, -1.92), 0.022, Color.WHITE)
	_leg(2, Vector3(0, 1.45, 2.95), 0.1, 0.035, 0.022)
	_prop(Vector3(0, 1.2, -3.2), 0.98, 2, 0.1, _steel)
	if not plain:
		_is(FIXED)
		for s: float in [-0.17, 0.17]:
			k.at_box(Vector3(s, 1.26, -3.07), Vector3(0.08, 0.06, 0.03), _dark)
	_cockpit(Vector3(0, 1.38, -1.82), Vector2(0.3, 0.13))
	_lights(Vector3(5.38, 2.24, -1.2), Vector3(0, 1.62, 3.55), Vector3(0, 2.55, 3.25))


## A crop duster: a long nose with the tank behind it, one seat high up, and pipes with
## nozzles below its wings.
func _locust() -> void:
	var rows := [[-4.5, 0.24, 1.5, 2.0, 1.76, 2.1], [-4.25, 0.35, 1.34, 2.12, 1.74, 2.2], [-3.4, 0.46, 1.08, 2.27, 1.7, 2.4], [-2.2, 0.55, 0.88, 2.4, 1.6, 2.8], [-0.62, 0.58, 0.8, 2.52, 1.62, 2.8, 1],
			[-0.12, 0.57, 0.8, 3.0, 1.62, 2.4], [-0.05, 0.57, 0.8, 3.02, 1.62, 2.4], [0.72, 0.55, 0.85, 2.98, 1.62, 2.4], [0.8, 0.55, 0.86, 2.95, 1.62, 2.4], [1.65, 0.45, 0.98, 2.5, 1.66, 2.6, 1], [3.2, 0.28, 1.3, 2.28, 1.75, 2.6], [4.75, 0.08, 1.75, 2.12, 1.92, 2.2]]
	var levels := [0, 35, 60, 78, 88, 100, 117, 138, 158, 180] if not plain else [0, 45, 78, 100, 138, 180]
	var coat := func(i: int, s: int) -> Array:
		return [MeshKit.hex("23365c"), false] if not plain and s == 4 or i == 3 and s == 8 else [Color.WHITE, true]
	var glass := [[4, 5, 6, 9], [6, 7, 6, 8], [8, 9, 6, 9]] if not plain else [[4, 5, 3, 5], [6, 7, 3, 4], [8, 9, 3, 5]]
	_body(rows, levels, coat, glass, Vector2i(4, 9), 0.0, _black)
	_wings(0.3, [[0.3, 0.34, Color.WHITE, true], [0.62, 0.34, Color.WHITE, true, FLAP], [4.2, 0.32, Color.WHITE, true, AILERON], [7.1, 0.3, Color.WHITE, true], [7.6, 0.24, MeshKit.hex("23365c"), false], [7.75, 0.1, Color.WHITE, true]])
	_foils([[Vector3(0.06, 2.0, 3.55), Vector3(0.06, 2.0, 4.85), 0.12, Color.WHITE, true, ELEVATOR], [Vector3(2.35, 2.0, 3.8), Vector3(2.35, 2.0, 4.85), 0.09, Color.WHITE, true], [Vector3(2.5, 2.0, 3.95), Vector3(2.5, 2.0, 4.8), 0.04, Color.WHITE, true]], Vector3.UP, 0.6, 1.0)
	_strut(Vector3(0.1, 2.75, 4.1), Vector3(1.4, 2.03, 4.2), 0.07, Color.WHITE, true)
	_foil([[Vector3(0, 1.8, 3.75), Vector3(0, 1.8, 4.9), 0.1, MeshKit.hex("23365c"), false, RUDDER], [Vector3(0, 2.2, 3.5), Vector3(0, 2.2, 5.0), 0.12, Color.WHITE, true, RUDDER], [Vector3(0, 3.55, 4.05), Vector3(0, 3.55, 5.0), 0.08, MeshKit.hex("23365c"), false], [Vector3(0, 3.68, 4.16), Vector3(0, 3.68, 4.95), 0.04, _white, false]], Vector3.RIGHT, 0.55, 1.0)
	for f: int in [0, 1]:
		_leg(f, Vector3(-0.4 if f == 0 else 0.4, 0.92, -2.2), 0.4, 0.14, 0.055)
	_leg(2, Vector3(0, 1.85, 4.05), 0.16, 0.06, 0.035)
	_prop(Vector3(0, 1.76, -4.62), 1.35, 3, 0.2, _steel)
	_is(METAL)
	for s: float in [-1.0, 1.0]: # exhausts
		_pipe(Vector3(s * 0.38, 1.9, -3.75), Vector3(s * 0.62, 1.95, -3.3), 0.1, _grey, true, 8)
	if not plain:
		_is(FIXED)
		for s: float in [-1.0, 1.0]:
			_pipe(Vector3(s * 0.6, 0.92, -0.72), Vector3(s * 6.2, 1.24, -0.72), 0.022, _steel)
			for n in 11:
				var x := 0.9 + n * 0.5
				k.at_box(Vector3(s * x, 0.86 + x * 0.055, -0.68), Vector3(0.022, 0.06, 0.04), _black)
			for x: float in [1.6, 3.4, 5.2]:
				_pipe(Vector3(s * x, 0.94 + x * 0.05, -0.72), Vector3(s * x, 1.16 + x * 0.05, -1.1), 0.015, _steel)
		k.at_box(Vector3(0, 0.86, -1.2), Vector3(0.2, 0.12, 0.35), _steel, Vector2(1.2, 1.2))
	_cockpit(Vector3(0, 2.3, -0.42), Vector2(0.32, 0.13))
	_lights(Vector3(7.75, 1.68, -1.9), Vector3(0, 2.1, 5.02), Vector3(0, 3.72, 4.6))
	_is(LAMP)
	for s: float in [-1.0, 1.0]:
		k.at_box(Vector3(s * 3.3, 1.42, -2.74), Vector3(0.12, 0.05, 0.03), _white)


## A twin with propellers, for a company or an ambulance service.
func _shearwater() -> void:
	var rows := [[-6.68, 0.05, 1.6, 1.72, 1.66, 2.0], [-6.45, 0.22, 1.46, 1.86, 1.66, 2.1], [-5.7, 0.45, 1.28, 2.02, 1.66, 2.3], [-4.85, 0.61, 1.15, 2.14, 1.74, 2.5, 1], [-4.15, 0.72, 1.07, 2.66, 1.84, 2.5], [-4.05, 0.73, 1.07, 2.68, 1.84, 2.5], [-3.55, 0.755, 1.05, 2.74, 1.85, 2.5],
			[-3.4, 0.76, 1.05, 2.75, 1.85, 2.5], [1.2, 0.76, 1.05, 2.75, 1.85, 2.5], [3.0, 0.6, 1.35, 2.72, 2.0, 2.4], [4.8, 0.36, 1.82, 2.64, 2.25, 2.2], [6.2, 0.1, 2.2, 2.5, 2.36, 2.0]]
	var levels := [0, 30, 52, 68, 76, 84, 100, 118, 136, 156, 180] if not plain else [0, 45, 76, 100, 136, 180]
	var dress := func(_i: int, s: int) -> Array:
		if plain:
			return [Color.WHITE, true] if s < 2 else [_white, false]
		return [Color.WHITE, true] if s < 3 or s == 4 else [_white, false]
	_body(rows, levels, dress, [[3, 4, 6, 10], [5, 6, 6, 8]] if not plain else [[3, 4, 3, 5], [5, 6, 3, 4]], Vector2i(2, 8))
	_ports(rows, [-2.9, -2.1, -1.3, -0.5, 0.3, 1.1], 2.15, Vector2(0.17, 0.18))
	_wings(0.3, [[0.3, 0.42, _white, false], [0.75, 0.42, _white, false, FLAP], [4.6, 0.26, _white, false, AILERON], [7.7, 0.17, _white, false], [8.1, 0.12, Color.WHITE, true], [8.3, 0.04, _white, false]])
	var pod := [[-3.7, 0.2, 1.42, 1.84, 1.63, 2.0], [-3.55, 0.29, 1.26, 1.92, 1.62, 2.2], [-2.9, 0.36, 1.12, 2.0, 1.6, 2.4], [-1.6, 0.38, 1.05, 2.02, 1.58, 2.4], [0.1, 0.33, 1.1, 1.9, 1.52, 2.4], [1.5, 0.06, 1.46, 1.66, 1.56, 2.0]]
	_pods(pod, [0, 40, 70, 100, 140, 180] if not plain else [0, 60, 120, 180], func(_i: int, s: int) -> Array: return [_white, false] if s > 1 or plain else [Color.WHITE, true], 2.62)
	for s: float in [-1.0, 1.0]:
		_prop(Vector3(s * 2.62, 1.63, -3.76), 1.25, 4, 0.2, _steel)
		_is(METAL)
		for q: float in [-1.0, 1.0]:
			_pipe(Vector3(s * 2.62 + q * 0.3, 1.62, -3.2), Vector3(s * 2.62 + q * 0.46, 1.66, -2.82), 0.075, _grey, false, 8)
	_foil([[Vector3(0, 2.4, 3.5), Vector3(0, 2.4, 6.05), 0.2, _white, false, RUDDER], [Vector3(0, 3.3, 4.36), Vector3(0, 3.3, 6.32), 0.18, Color.WHITE, true, RUDDER], [Vector3(0, 4.42, 5.2), Vector3(0, 4.42, 6.52), 0.15, _white, false]], Vector3.RIGHT, 0.68, 1.0)
	_foils([[Vector3(0, 4.46, 5.0), Vector3(0, 4.46, 6.4), 0.15, Color.WHITE, true, ELEVATOR], [Vector3(2.7, 4.46, 5.75), Vector3(2.7, 4.46, 6.55), 0.09, _white, false], [Vector3(2.82, 4.46, 5.95), Vector3(2.82, 4.46, 6.5), 0.04, _white, false]], Vector3.UP, 0.64, 1.0)
	_foil([[Vector3(0, 2.25, 4.6), Vector3(0, 2.25, 5.9), 0.05, _white, false], [Vector3(0, 1.75, 5.3), Vector3(0, 1.75, 5.75), 0.03, _white, false]], Vector3.RIGHT, 0.74, 1.0, false)
	_leg(0, Vector3(0, 1.3, -4.6), 0.27, 0.08, 0.05, GEAR)
	_leg(1, Vector3(-2.62, 1.35, -0.3), 0.33, 0.1, 0.06, GEAR, 1, 0.17)
	_leg(2, Vector3(2.62, 1.35, -0.3), 0.33, 0.1, 0.06, GEAR, 1, 0.17)
	_cockpit(Vector3(0, 2.0, -4.22), Vector2(0.52, 0.17))
	_lights(Vector3(8.3, 2.16, -0.7), Vector3(0, 4.46, 6.6), Vector3(0, 4.56, 5.5))
	_is(LAMP)
	k.at_box(Vector3(0, 1.36, -5.95), Vector3(0.12, 0.05, 0.05), _white)


## A small jet with its engines at the tail.
func _peregrine() -> void:
	var rows := [[-7.8, 0.05, 1.2, 1.32, 1.26, 2.0], [-7.5, 0.24, 1.04, 1.5, 1.27, 2.0], [-6.8, 0.47, 0.87, 1.75, 1.31, 2.1], [-5.95, 0.66, 0.78, 1.98, 1.42, 2.2, 1], [-5.2, 0.76, 0.73, 2.5, 1.6, 2.2], [-5.1, 0.77, 0.73, 2.53, 1.62, 2.2], [-4.55, 0.795, 0.72, 2.63, 1.68, 2.2],
			[-4.4, 0.8, 0.72, 2.65, 1.7, 2.2], [1.6, 0.8, 0.74, 2.65, 1.7, 2.2], [3.4, 0.7, 1.12, 2.63, 1.88, 2.2], [5.0, 0.47, 1.6, 2.58, 2.1, 2.1], [6.4, 0.2, 2.0, 2.48, 2.25, 2.0], [7.0, 0.05, 2.2, 2.4, 2.3, 2.0]]
	var levels := [0, 30, 56, 70, 76, 82, 98, 116, 136, 157, 180] if not plain else [0, 45, 76, 98, 136, 180]
	var dress := func(_i: int, s: int) -> Array:
		return [Color.WHITE, true] if not plain and (s == 3 or s == 5 and false) else [MeshKit.hex("2b3138"), false] if not plain and s == 4 else [_white, false]
	_body(rows, levels, dress, [[3, 4, 6, 10], [5, 6, 6, 8]] if not plain else [[3, 4, 3, 5], [5, 6, 3, 4]], Vector2i(2, 8))
	_ports(rows, [-3.6, -2.8, -2.0, -1.2, -0.4, 0.4], 2.06, Vector2(0.17, 0.21))
	_body([[-2.6, 0.1, 0.66, 0.9, 0.8, 2.2], [-1.6, 0.62, 0.58, 1.1, 0.82, 2.6], [1.4, 0.62, 0.58, 1.1, 0.82, 2.6], [3.0, 0.1, 0.95, 1.2, 1.1, 2.2]], [0, 45, 90, 135, 180], func(_i: int, _s: int) -> Array: return [_white, false])
	_wings(0.3, [[0.3, 0.38, _white, false], [0.85, 0.36, _white, false, FLAP], [4.6, 0.24, _white, false, AILERON], [7.3, 0.13, _white, false], [7.95, 0.09, _white, false], [8.13, 0.03, _white, false]])
	var pod := [[1.35, 0.33, 1.87, 2.53, 2.2, 2.0], [1.42, 0.41, 1.79, 2.61, 2.2, 2.0], [2.2, 0.45, 1.75, 2.65, 2.2, 2.0], [3.3, 0.36, 1.84, 2.56, 2.2, 2.0], [3.85, 0.25, 1.95, 2.45, 2.2, 2.0]]
	_pods(pod, [0, 36, 72, 108, 144, 180] if not plain else [0, 60, 120, 180], func(i: int, _s: int) -> Array: return [_steel, false] if i == 0 else [Color.WHITE, true], 1.32, _black, _black)
	for s: float in [-1.0, 1.0]: # what holds them
		_foil([[Vector3(s * 0.55, 2.2, 1.9), Vector3(s * 0.55, 2.2, 3.7), 0.14, _white, false], [Vector3(s * 1.0, 2.2, 1.9), Vector3(s * 1.0, 2.2, 3.5), 0.14, _white, false]], Vector3.UP, 0.74, 1.0, false)
	_foil([[Vector3(0, 2.4, 3.7), Vector3(0, 2.4, 6.6), 0.24, _white, false, RUDDER], [Vector3(0, 3.35, 5.1), Vector3(0, 3.35, 7.05), 0.2, Color.WHITE, true, RUDDER], [Vector3(0, 4.5, 6.15), Vector3(0, 4.5, 7.55), 0.16, _white, false]], Vector3.RIGHT, 0.7, 1.0)
	_foils([[Vector3(0, 4.54, 6.1), Vector3(0, 4.54, 7.6), 0.16, _white, false, ELEVATOR], [Vector3(2.85, 4.54, 7.0), Vector3(2.85, 4.54, 7.75), 0.08, _white, false], [Vector3(3.0, 4.54, 7.2), Vector3(3.0, 4.54, 7.74), 0.03, _white, false]], Vector3.UP, 0.68, 1.0)
	_leg(0, Vector3(0, 1.0, -5.6), 0.22, 0.07, 0.045, GEAR, 1)
	_leg(1, Vector3(-2.35, 0.98, 0.3), 0.28, 0.09, 0.055, GEAR, 1)
	_leg(2, Vector3(2.35, 0.98, 0.3), 0.28, 0.09, 0.055, GEAR, 1)
	_cockpit(Vector3(0, 1.8, -5.42), Vector2(0.54, 0.16))
	_lights(Vector3(8.13, 1.43, -0.3), Vector3(0, 4.5, 7.66), Vector3(0, 4.64, 6.6))
	_is(LAMP)
	for s: float in [-1.0, 1.0]:
		k.at_box(Vector3(s * 1.7, 0.94, -1.12), Vector3(0.1, 0.05, 0.05), _white)


## A bush plane on floats.
func _pelican() -> void:
	var rows := [[-4.35, 0.5, 1.45, 2.45, 1.95, 2.0], [-4.24, 0.6, 1.35, 2.55, 1.95, 2.0], [-3.5, 0.625, 1.3, 2.57, 1.93, 2.1, 1], [-3.42, 0.6, 1.2, 2.52, 1.9, 2.4], [-3.02, 0.64, 1.07, 2.5, 1.9, 2.8, 1], [-2.45, 0.665, 1.02, 3.0, 2.0, 3.2], [-2.37, 0.67, 1.0, 3.0, 2.0, 3.2],
			[-1.5, 0.68, 1.0, 3.02, 2.0, 3.2], [-1.41, 0.68, 1.0, 3.02, 2.0, 3.2], [-0.6, 0.67, 1.02, 3.02, 2.0, 3.2], [-0.51, 0.66, 1.03, 3.02, 2.0, 3.2], [0.4, 0.56, 1.12, 2.86, 2.0, 3.0], [2.3, 0.34, 1.5, 2.66, 2.1, 2.6], [4.1, 0.13, 1.95, 2.46, 2.22, 2.3], [4.5, 0.04, 2.08, 2.38, 2.24, 2.0]]
	var levels := [0, 36, 58, 74, 88, 100, 122, 145, 164, 180] if not plain else [0, 45, 74, 100, 145, 180]
	var coat := func(i: int, s: int) -> Array:
		return [_cream, false] if s == (3 if not plain else 2) or i < 2 else [Color.WHITE, true]
	var glass := [[4, 5, 5, 9], [6, 7, 5, 8], [8, 9, 5, 8]] if not plain else [[4, 5, 3, 5], [6, 7, 3, 4], [8, 9, 3, 4]]
	_body(rows, levels, coat, glass, Vector2i(3, 11), 0.0, _black)
	_ports(rows, [0.1], 2.45, Vector2(0.17, 0.17))
	_wings(0.0, [[0.0, 0.3, _cream, false], [0.7, 0.3, Color.WHITE, true, FLAP], [3.6, 0.28, Color.WHITE, true, AILERON], [6.6, 0.26, _cream, false], [7.15, 0.2, _cream, false], [7.32, 0.06, _cream, false]])
	_strut(Vector3(0.62, 1.2, -1.45), Vector3(3.2, 2.9, -1.55), 0.2, _cream)
	_foils([[Vector3(0.05, 2.3, 3.5), Vector3(0.05, 2.3, 4.72), 0.11, _cream, false, ELEVATOR], [Vector3(2.0, 2.3, 3.66), Vector3(2.0, 2.3, 4.7), 0.09, _cream, false], [Vector3(2.38, 2.3, 3.9), Vector3(2.38, 2.3, 4.6), 0.04, _cream, false]], Vector3.UP, 0.56, 1.0)
	_foil([[Vector3(0, 2.12, 3.4), Vector3(0, 2.12, 4.6), 0.1, Color.WHITE, true, RUDDER], [Vector3(0, 2.6, 3.2), Vector3(0, 2.6, 4.86), 0.12, Color.WHITE, true, RUDDER], [Vector3(0, 3.3, 3.7), Vector3(0, 3.3, 4.98), 0.1, _cream, false, RUDDER], [Vector3(0, 3.75, 4.02), Vector3(0, 3.75, 4.86), 0.07, _cream, false], [Vector3(0, 3.9, 4.24), Vector3(0, 3.9, 4.6), 0.03, _cream, false]], Vector3.RIGHT, 0.56, 1.0)
	_foil([[Vector3(0, 2.5, 1.2), Vector3(0, 2.5, 3.5), 0.05, Color.WHITE, true], [Vector3(0, 2.95, 3.36), Vector3(0, 2.95, 3.6), 0.04, Color.WHITE, true]], Vector3.RIGHT, 0.74, 1.0, false)
	_prop(Vector3(0, 1.95, -4.55), 1.3, 3, 0.17, _steel)
	if not plain:
		_is(METAL)
		for n in 9: # its cylinders
			var a := TAU * n / 9.0
			k.at_box(Vector3(cos(a) * 0.36, 1.95 + sin(a) * 0.36, -4.33), Vector3(0.07, 0.07, 0.05), _grey)
		_pipe(Vector3(0.36, 1.42, -3.9), Vector3(0.36, 1.12, -3.5), 0.07, _grey, false, 8)
	var ribs := [[-5.0, 0.05, 0.2, 0.26, 0.4], [-4.4, 0.25, -0.12, 0.12, 0.46], [-3.2, 0.37, -0.36, -0.12, 0.49], [-0.6, 0.39, -0.42, -0.14, 0.49], [-0.55, 0.39, -0.28, -0.08, 0.49], [1.6, 0.29, -0.04, 0.12, 0.46], [2.8, 0.09, 0.2, 0.27, 0.42]]
	for s: float in [-1.0, 1.0]:
		var c := s * 1.4
		for i in ribs.size() - 1:
			var a: Array = ribs[i]
			var b: Array = ribs[i + 1]
			for q: float in [-1.0, 1.0]:
				var lines: Array[Array] = []
				for r: Array in [a, b]:
					lines.append([Vector3(c, r[2], r[0]), Vector3(c + q * r[1], r[3], r[0]), Vector3(c + q * r[1] * 0.92, r[4] - 0.1, r[0]), Vector3(c + q * r[1] * 0.62, r[4], r[0]), Vector3(c, r[4], r[0])])
				for j in 4:
					_is(PAINT, j == 0 and false)
					var col := _light if j != 0 else _grey
					if i < 2 and j > 0:
						_is(PAINT, true)
						col = Color.WHITE
					var p: Array[Vector3] = [lines[1][j], lines[0][j], lines[0][j + 1], lines[1][j + 1]]
					if q < 0.0:
						p.reverse()
					k.quad(p[0], p[1], p[2], p[3], col)
		_is(FIXED)
		if not plain: # a rudder for the water, and cleats
			k.at_box(Vector3(c, 0.12, 2.86), Vector3(0.015, 0.2, 0.12), _grey)
	_strut(Vector3(0.5, 1.14, -3.0), Vector3(1.4, 0.47, -3.5), 0.1, _light)
	_strut(Vector3(0.5, 1.14, -2.9), Vector3(1.4, 0.47, -2.2), 0.1, _light)
	_strut(Vector3(0.52, 1.08, -1.0), Vector3(1.4, 0.47, -1.5), 0.1, _light)
	_strut(Vector3(0.52, 1.1, -0.5), Vector3(1.4, 0.47, 0.2), 0.1, _light)
	_is(PAINT)
	for z: float in [-3.3, -0.4]:
		_pipe(Vector3(-1.4, 0.44, z), Vector3(1.4, 0.44, z), 0.045, _light, true)
	_cockpit(Vector3(0, 2.2, -2.78), Vector2(0.5, 0.17))
	_lights(Vector3(7.32, 3.12, -1.4), Vector3(0, 2.6, 4.88), Vector3(0, 3.94, 4.4))
	_is(LAMP)
	k.at_box(Vector3(-5.2, 3.02, -2.16), Vector3(0.12, 0.06, 0.03), _white)


## An airliner with two engines under its wings.
func _condor() -> void:
	var rows := [[-19.75, 0.08, 2.52, 2.74, 2.63, 2.0], [-19.4, 0.52, 2.12, 3.18, 2.62, 2.0], [-18.8, 0.95, 1.8, 3.62, 2.66, 2.0], [-18.2, 1.24, 1.6, 3.92, 2.76, 2.1, 1], [-17.4, 1.53, 1.44, 4.66, 2.95, 2.1], [-17.3, 1.55, 1.43, 4.72, 2.97, 2.1], [-16.75, 1.68, 1.36, 4.95, 3.08, 2.1], [-16.6, 1.7, 1.35, 5.0, 3.1, 2.1], [-15.7, 1.82, 1.28, 5.2, 3.22, 2.1],
			[-14.4, 1.88, 1.25, 5.27, 3.26, 2.1], [6.0, 1.88, 1.25, 5.27, 3.26, 2.1], [10.5, 1.8, 1.62, 5.27, 3.5, 2.1], [14.0, 1.42, 2.4, 5.2, 3.9, 2.1], [17.2, 0.76, 3.42, 4.98, 4.3, 2.0], [19.1, 0.28, 4.12, 4.74, 4.5, 2.0], [19.6, 0.1, 4.32, 4.6, 4.48, 2.0]]
	var levels := [0, 24, 46, 64, 78, 92, 103, 116, 130, 146, 163, 180] if not plain else [0, 40, 78, 103, 130, 180]
	var dress := func(i: int, s: int) -> Array:
		if s < (2 if not plain else 1):
			return [_light, false]
		return [Color.WHITE, true] if s == (3 if not plain else 2) and i > 1 or i > 11 else [_white, false]
	_body(rows, levels, dress, [[3, 4, 6, 11], [5, 6, 6, 8]] if not plain else [[3, 4, 3, 5]], Vector2i(2, 8))
	if not plain:
		var zs: Array = []
		for n in 52:
			if n != 6 and n != 45:
				zs.append(-14.2 + n * 0.51)
		_ports(rows, zs.slice(0, 48), 3.82, Vector2(0.12, 0.17), 0.8)
		for z: float in [-15.6, 12.6]: # the outlines of its doors
			var frame := PackedVector2Array()
			for q: Vector2 in [Vector2(-0.42, 2.75), Vector2(-0.42, 3.2), Vector2(-0.42, 3.7), Vector2(-0.42, 4.2), Vector2(-0.42, 4.6), Vector2(0.42, 4.6), Vector2(0.42, 4.2), Vector2(0.42, 3.7), Vector2(0.42, 3.2), Vector2(0.42, 2.75), Vector2(-0.42, 2.75)]:
				frame.append(q + Vector2(z, 0.0 if z < 0.0 else 0.25))
			_seam(rows, frame, 0.035, _grey)
	else:
		_ports(rows, [-11.0, -5.0, 1.0, 7.0], 3.82, Vector2(3.3, 0.1), 1.0)
	_body([[-8.0, 0.3, 1.2, 1.6, 1.4, 2.2], [-6.0, 1.75, 1.05, 2.4, 1.6, 2.8], [2.0, 1.75, 1.05, 2.4, 1.6, 2.8], [5.0, 0.3, 1.25, 1.6, 1.4, 2.2]], [0, 45, 90, 135, 180], func(_i: int, _s: int) -> Array: return [_light, false])
	# Its wings are swept back; behind them the flaps, straight across as far as the engines.
	var w: Array = AirDB.WINGS[CarDB.CONDOR - AirDB.FIRST]
	var ribs: Array = []
	for r: Array in [[0.6, 0.95, 0.0, FLAP], [1.9, 0.9, 0.0, FLAP], [5.8, 0.55, 0.35, FLAP], [12.0, 0.32, 0.0, AILERON], [16.6, 0.2, 0.0, PAINT], [17.1, 0.17, 0.0, PAINT]]:
		var t: float = r[0] / w[1]
		var y: float = w[0] + w[2] * t
		ribs.append([Vector3(r[0], y, lerpf(w[3], w[5], t)), Vector3(r[0], y - 0.05, lerpf(w[4], w[6], t) - r[2]), r[1], _light, false, r[3]])
	var tip: Array = ribs[-1]
	tip[3] = Color.WHITE
	tip[4] = true
	ribs.append([tip[0] + Vector3(0.42, 0.55, 0.65), tip[1] + Vector3(0.42, 0.55, 0.35), 0.12, Color.WHITE, true])
	ribs.append([tip[0] + Vector3(0.75, 2.3, 1.75), tip[1] + Vector3(0.75, 2.3, 1.05), 0.05, Color.WHITE, true])
	_foils(ribs)
	var pod := [[-8.7, 0.86, 0.72, 2.42, 1.6, 2.0], [-8.55, 1.0, 0.58, 2.56, 1.6, 2.0], [-7.4, 1.08, 0.52, 2.65, 1.6, 2.0], [-5.6, 0.92, 0.72, 2.5, 1.62, 2.0], [-4.7, 0.62, 1.02, 2.26, 1.64, 2.0]]
	_pods(pod, [0, 26, 52, 78, 104, 130, 156, 180] if not plain else [0, 45, 90, 135, 180], func(i: int, _s: int) -> Array: return [_steel, false] if i == 0 else [Color.WHITE, true], 4.83, _black, _black)
	for s: float in [-1.0, 1.0]:
		_is(METAL)
		k.column(Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(s * 4.83, 1.64, -4.75)), 0.42, 0.0, 1.1, 6 if plain else 12, _grey)
		_foil([[Vector3(s * 4.83, 2.35, -7.6), Vector3(s * 4.83, 2.0, -3.4), 0.3, _light, false], [Vector3(s * 4.83, 2.7, -6.0), Vector3(s * 4.83, 2.3, -2.6), 0.3, _light, false]], Vector3.RIGHT, 0.74, 1.0, false)
		if not plain: # the fan, a little inside
			_is(METAL)
			k.column(Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(s * 4.83, 1.58, -8.66)), 0.2, 0.0, 0.3, 10, _steel)
			_is(FIXED)
			for n in 18:
				var a := TAU * n / 18.0
				_pipe(Vector3(s * 4.83, 1.58, -8.71), Vector3(s * 4.83 + cos(a) * 0.8, 1.58 + sin(a) * 0.8, -8.71), 0.02, _grey, false, 3)
	_foil([[Vector3(0, 4.9, 12.2), Vector3(0, 4.9, 18.1), 0.55, Color.WHITE, true, RUDDER], [Vector3(0, 6.2, 13.9), Vector3(0, 6.2, 18.5), 0.48, Color.WHITE, true, RUDDER], [Vector3(0, 9.6, 16.1), Vector3(0, 9.6, 19.35), 0.32, _white, false, RUDDER], [Vector3(0, 12.4, 17.85), Vector3(0, 12.4, 19.75), 0.2, _white, false], [Vector3(0, 12.5, 18.1), Vector3(0, 12.5, 19.7), 0.1, _white, false]], Vector3.RIGHT, 0.72, 1.0)
	_foil([[Vector3(0, 5.1, 9.0), Vector3(0, 5.1, 14.5), 0.1, Color.WHITE, true], [Vector3(0, 6.3, 13.75), Vector3(0, 6.3, 14.6), 0.08, Color.WHITE, true]], Vector3.RIGHT, 0.74, 1.0, false)
	_foils([[Vector3(0.2, 4.62, 14.8), Vector3(0.2, 4.62, 18.6), 0.36, _light, false, ELEVATOR], [Vector3(6.9, 5.1, 17.95), Vector3(6.9, 5.1, 19.5), 0.16, _light, false], [Vector3(7.17, 5.12, 18.3), Vector3(7.17, 5.12, 19.5), 0.06, _light, false]], Vector3.UP, 0.7, 1.0)
	_leg(0, Vector3(0, 1.75, -15.75), 0.34, 0.1, 0.09, GEAR, 1, 0.2)
	_leg(1, Vector3(-2.86, 1.9, -0.15), 0.56, 0.2, 0.14, GEAR, 1, 0.43)
	_leg(2, Vector3(2.86, 1.9, -0.15), 0.56, 0.2, 0.14, GEAR, 1, 0.43)
	_cockpit(Vector3(0, 3.62, -17.62), Vector2(0.95, 0.2))
	_lights(Vector3(17.6, 4.2, 3.0), Vector3(0, 4.5, 19.68), Vector3(0, 5.36, -2.0))
	_is(LAMP)
	for s: float in [-1.0, 1.0]:
		k.at_box(Vector3(s * 2.3, 2.02, -5.92), Vector3(0.22, 0.1, 0.1), _white)


## A fighter with two engines side by side and two seats, one behind the other: thin wings, a
## long nose, and a mouth for the air on either side.
func _gyrfalcon() -> void:
	var rows := [[-7.4, 0.02, 1.43, 1.48, 1.455, 2.0], [-6.9, 0.14, 1.32, 1.60, 1.45, 2.0], [-6.1, 0.29, 1.18, 1.76, 1.45, 2.05], [-5.2, 0.41, 1.07, 1.92, 1.47, 2.1], [-4.5, 0.475, 1.02, 2.02, 1.5, 2.2, 1], [-3.86, 0.50, 0.99, 2.44, 1.52, 2.15], [-3.79, 0.50, 0.99, 2.46, 1.52, 2.15],
			[-2.78, 0.52, 0.96, 2.57, 1.53, 2.2], [-2.70, 0.52, 0.96, 2.57, 1.53, 2.2], [-1.62, 0.53, 0.94, 2.50, 1.54, 2.2], [-0.95, 0.55, 0.93, 2.30, 1.54, 2.3, 1], [0.6, 0.60, 0.93, 2.16, 1.52, 2.6], [2.8, 0.64, 0.94, 2.08, 1.5, 2.8], [5.2, 0.62, 1.0, 1.98, 1.49, 2.8], [6.5, 0.56, 1.08, 1.88, 1.48, 2.6], [6.95, 0.52, 1.14, 1.82, 1.48, 2.4]]
	var levels := [0, 34, 62, 84, 98, 112, 126, 144, 162, 180] if not plain else [0, 50, 90, 112, 144, 180]
	var low := MeshKit.hex("a3abaf")
	var coat := func(i: int, s: int) -> Array:
		if i == 0 or i < 2 and plain: # the radar is behind that
			return [MeshKit.hex("3a3f44"), false]
		if i in [3, 4] and s > (6 if not plain else 3): # so that the pilot is not dazzled
			return [_black, false]
		return [low, false] if s < (3 if not plain else 1) else [Color.WHITE, true]
	_body(rows, levels, coat, [[4, 5, 5, 9], [6, 7, 5, 9], [8, 9, 5, 9], [9, 10, 6, 9]] if not plain else [[4, 5, 3, 5], [6, 7, 3, 5], [8, 10, 3, 5]], Vector2i(4, 10), 0.0, Color.TRANSPARENT, _black)
	var duct := [[-1.75, 0.15, 1.16, 1.86, 1.5, 3.4], [-1.68, 0.19, 1.12, 1.90, 1.5, 3.4, 1], [0.4, 0.26, 1.02, 1.95, 1.48, 3.4], [3.0, 0.27, 1.0, 1.92, 1.47, 3.0], [5.0, 0.2, 1.06, 1.86, 1.47, 2.6], [6.4, 0.06, 1.25, 1.68, 1.47, 2.2]]
	_pods(duct, [0, 40, 70, 90, 110, 140, 180] if not plain else [0, 60, 120, 180], func(_i: int, s: int) -> Array: return [low, false] if s < (2 if not plain else 1) else [Color.WHITE, true], 0.70, _black)
	_wings(0.6, [[0.6, 0.18, Color.WHITE, true], [0.9, 0.18, Color.WHITE, true, FLAP], [2.5, 0.12, Color.WHITE, true, AILERON], [3.9, 0.07, Color.WHITE, true], [4.22, 0.05, Color.WHITE, true], [4.3, 0.02, Color.WHITE, true]])
	_foil([[Vector3(0.75, 1.5, -3.2), Vector3(0.75, 1.48, -1.4), 0.03, Color.WHITE, true], [Vector3(1.18, 1.42, -1.55), Vector3(1.18, 1.40, -1.2), 0.03, Color.WHITE, true]], Vector3.UP, 0.74, 1.0) # the wing begins far ahead
	_foil([[Vector3(-0.75, 1.5, -3.2), Vector3(-0.75, 1.48, -1.4), 0.03, Color.WHITE, true], [Vector3(-1.18, 1.42, -1.55), Vector3(-1.18, 1.40, -1.2), 0.03, Color.WHITE, true]], Vector3.UP, 0.74, 1.0)
	for s: float in [-1.0, 1.0]: # rails at the tips of its wings
		_is(PAINT)
		_pipe(Vector3(s * 4.33, 1.34, 0.9), Vector3(s * 4.33, 1.34, 3.1), 0.05, low, true, 8)
		_is(METAL)
		k.column(Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(s * 0.27, 1.47, 6.6)), 0.30, 0.235, 0.8, 7 if plain else 16, MeshKit.hex("6f6a64"))
		_is(FIXED)
		k.column(Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(s * 0.27, 1.47, 7.395)), 0.2, 0.2, 0.012, 7 if plain else 16, _black)
	_foils([[Vector3(0.55, 1.34, 5.0), Vector3(0.55, 1.34, 6.75), 0.10, Color.WHITE, true, ELEVATOR], [Vector3(1.95, 1.24, 6.05), Vector3(1.95, 1.24, 7.05), 0.05, Color.WHITE, true], [Vector3(2.08, 1.23, 6.3), Vector3(2.08, 1.23, 7.05), 0.02, Color.WHITE, true]], Vector3.UP, 0.35, 1.0)
	_foil([[Vector3(0, 1.9, 3.1), Vector3(0, 1.9, 6.7), 0.16, Color.WHITE, true, RUDDER], [Vector3(0, 2.45, 4.25), Vector3(0, 2.45, 6.9), 0.13, Color.WHITE, true, RUDDER], [Vector3(0, 3.55, 5.55), Vector3(0, 3.55, 7.1), 0.08, Color.WHITE, true], [Vector3(0, 3.95, 6.0), Vector3(0, 3.95, 7.18), 0.05, low, false], [Vector3(0, 4.05, 6.25), Vector3(0, 4.05, 7.1), 0.03, low, false]], Vector3.RIGHT, 0.74, 1.0)
	_leg(0, Vector3(0, 1.12, -4.2), 0.21, 0.07, 0.05, GEAR, 1)
	_leg(1, Vector3(-0.85, 1.25, 1.0), 0.3, 0.1, 0.06, GEAR, 1)
	_leg(2, Vector3(0.85, 1.25, 1.0), 0.3, 0.1, 0.06, GEAR, 1)
	_cockpit(Vector3(0, 1.93, -3.98), Vector2(0.32, 0.13))
	if not plain: # what is in front of the second one
		_is(SOFT)
		k.at_box(Vector3(0, 1.95, -2.72), Vector3(0.32, 0.14, 0.06), _dark, Vector2(0.92, 1.0))
		_is(METAL)
		_pipe(Vector3(0, 1.455, -7.42), Vector3(0, 1.455, -8.0), 0.014, _grey)
	_lights(Vector3(4.33, 1.34, 0.86), Vector3(0, 1.72, 7.1), Vector3(0, 2.18, 1.2))
	_is(LAMP)
	k.at_box(Vector3(0, 0.92, -3.6), Vector3(0.08, 0.04, 0.05), _white)


# ------------------------------------------------------------ the helicopters

## A small one with a piston engine: a round cabin, a high mast and a thin tail.
func _mayfly() -> void:
	var rows := [[-4.5, 0.14, 0.95, 1.28, 1.12, 2.1], [-4.32, 0.36, 0.74, 1.6, 1.15, 2.2, 1], [-3.95, 0.54, 0.58, 1.94, 1.2, 2.3], [-3.42, 0.64, 0.51, 2.2, 1.25, 2.4], [-3.34, 0.645, 0.51, 2.22, 1.25, 2.5], [-2.6, 0.66, 0.5, 2.29, 1.25, 2.7], [-2.51, 0.66, 0.5, 2.29, 1.25, 2.7], [-1.85, 0.64, 0.51, 2.26, 1.25, 2.7], [-1.76, 0.63, 0.52, 2.24, 1.26, 2.7],
			[-0.95, 0.46, 0.76, 2.04, 1.38, 2.6], [-0.3, 0.2, 1.26, 1.86, 1.55, 2.2], [0.05, 0.12, 1.43, 1.74, 1.58, 2.0], [3.95, 0.07, 1.63, 1.79, 1.71, 2.0], [4.05, 0.03, 1.66, 1.76, 1.71, 2.0]]
	var levels := [0, 34, 56, 70, 80, 92, 112, 134, 156, 180] if not plain else [0, 45, 70, 92, 134, 180]
	var dress := func(_i: int, s: int) -> Array:
		return [_white, false] if s == (3 if not plain else 2) else [Color.WHITE, true]
	_body(rows, levels, dress, [[1, 3, 4, 9], [4, 5, 4, 7], [6, 7, 4, 7]] if not plain else [[1, 3, 2, 5], [4, 5, 3, 4], [6, 7, 3, 4]], Vector2i(1, 9))
	_is(PAINT, true)
	if not plain:
		_pipe(Vector3(0, 1.6, -4.34), Vector3(0, 1.95, -3.95), 0.02, Color.WHITE)
		_pipe(Vector3(0, 1.95, -3.95), Vector3(0, 2.21, -3.42), 0.02, Color.WHITE)
	_foil([[Vector3(0, 2.1, -2.75), Vector3(0, 2.1, -1.3), 0.42, Color.WHITE, true], [Vector3(0, 2.96, -2.33), Vector3(0, 2.96, -1.82), 0.22, Color.WHITE, true]], Vector3.RIGHT, 0.74, 1.0)
	_rotors(2.9, 0.26, Vector3(-0.24, 1.71, 3.82), 0.74)
	_foil([[Vector3(0.0, 1.2, 4.02), Vector3(0.0, 1.2, 4.32), 0.03, Color.WHITE, true], [Vector3(0.0, 1.7, 3.6), Vector3(0.0, 1.7, 4.1), 0.05, Color.WHITE, true], [Vector3(0.0, 2.6, 4.05), Vector3(0.0, 2.6, 4.4), 0.03, Color.WHITE, true]], Vector3.RIGHT, 0.74, 1.0)
	_foil([[Vector3(0.03, 1.7, 3.62), Vector3(0.03, 1.7, 4.0), 0.04, _white, false], [Vector3(0.72, 1.7, 3.72), Vector3(0.72, 1.7, 4.0), 0.03, _white, false]], Vector3.UP, 0.74, 1.0)
	_skids(-3.45, -0.6, 0.6, 0.42, _light)
	_cockpit(Vector3(0, 1.12, -3.82), Vector2(0.2, 0.2))
	_lights(Vector3(0.66, 0.92, -3.0), Vector3(0, 1.71, 4.08), Vector3(0, 1.86, 2.4))
	_is(LAMP)
	k.at_box(Vector3(0, 1.0, -4.5), Vector3(0.12, 0.05, 0.03), _white)


## The one that everybody knows from the news: a turbine above the cabin, and a fin that
## points up and down.
func _cricket() -> void:
	var rows := [[-4.75, 0.1, 0.84, 1.02, 0.93, 2.1], [-4.5, 0.34, 0.66, 1.2, 0.94, 2.3], [-4.05, 0.5, 0.54, 1.38, 0.98, 2.5], [-3.65, 0.57, 0.5, 1.5, 1.04, 2.7, 1], [-3.05, 0.61, 0.48, 2.06, 1.15, 2.8], [-2.95, 0.615, 0.48, 2.1, 1.16, 2.8], [-2.35, 0.62, 0.48, 2.14, 1.16, 2.9], [-2.24, 0.62, 0.48, 2.14, 1.16, 2.9],
			[-1.42, 0.62, 0.5, 2.14, 1.17, 2.9], [-1.32, 0.61, 0.51, 2.13, 1.18, 2.9], [-0.6, 0.52, 0.62, 2.08, 1.25, 2.7], [0.1, 0.31, 0.94, 1.94, 1.42, 2.4], [0.6, 0.18, 1.28, 1.82, 1.56, 2.1], [4.2, 0.1, 1.66, 1.88, 1.77, 2.0], [4.5, 0.04, 1.7, 1.84, 1.77, 2.0]]
	var levels := [0, 34, 54, 66, 74, 92, 114, 136, 157, 180] if not plain else [0, 45, 74, 92, 136, 180]
	var dress := func(_i: int, s: int) -> Array:
		if plain:
			return [_white, false] if s < 2 else [Color.WHITE, true]
		return [_white, false] if s < 3 else [MeshKit.hex("d6b45c"), false] if s == 3 else [Color.WHITE, true]
	_body(rows, levels, dress, [[3, 4, 5, 9], [5, 6, 5, 7], [7, 8, 5, 7]] if not plain else [[3, 4, 3, 5], [5, 6, 3, 4], [7, 8, 3, 4]], Vector2i(2, 10))
	if not plain: # the windows below its nose, and a bar in the middle of the windshield
		_is(PAINT, true)
		_pipe(Vector3(0, 1.51, -3.66), Vector3(0, 2.07, -3.05), 0.025, Color.WHITE)
	_body([[-2.95, 0.08, 2.0, 2.14, 2.06, 2.0], [-2.45, 0.27, 1.95, 2.46, 2.1, 2.3], [-1.6, 0.34, 1.95, 2.56, 2.1, 2.5], [-0.6, 0.33, 1.9, 2.5, 2.05, 2.5], [0.05, 0.22, 1.8, 2.22, 1.95, 2.3], [0.5, 0.06, 1.7, 1.94, 1.8, 2.0]], [0, 60, 90, 125, 155, 180] if not plain else [0, 90, 140, 180], func(_i: int, _s: int) -> Array: return [Color.WHITE, true])
	_is(METAL)
	for s: float in [-1.0, 1.0]: # exhausts
		_pipe(Vector3(s * 0.12, 2.42, -0.75), Vector3(s * 0.2, 2.68, -0.5), 0.08, _grey, true, 8)
		if not plain:
			_is(FIXED)
			k.at_box(Vector3(s * 0.335, 2.28, -1.15), Vector3(0.012, 0.1, 0.35), _black)
			_is(METAL)
	_rotors(2.5, 0.33, Vector3(-0.26, 1.78, 4.28), 0.82)
	_foil([[Vector3(0, 0.95, 4.28), Vector3(0, 0.95, 4.62), 0.05, Color.WHITE, true], [Vector3(0, 1.77, 3.82), Vector3(0, 1.77, 4.5), 0.09, Color.WHITE, true], [Vector3(0, 2.85, 4.36), Vector3(0, 2.85, 4.74), 0.05, _white, false]], Vector3.RIGHT, 0.74, 1.0)
	_foils([[Vector3(0.08, 1.72, 2.0), Vector3(0.08, 1.72, 2.48), 0.07, _white, false], [Vector3(0.98, 1.72, 2.0), Vector3(0.98, 1.72, 2.48), 0.05, _white, false]], Vector3.DOWN)
	_skids(-3.35, -0.5, 0.55, 0.4, _white)
	_cockpit(Vector3(0, 1.22, -3.5), Vector2(0.26, 0.2))
	_lights(Vector3(0.98, 1.72, 2.2), Vector3(0, 1.77, 4.55), Vector3(0, 2.9, 4.55))
	_is(LAMP)
	k.at_box(Vector3(0, 0.62, -4.38), Vector3(0.12, 0.05, 0.04), _white)


## A large one with sliding doors, for a whole crew.
func _bumblebee() -> void:
	var rows := [[-6.42, 0.14, 0.98, 1.26, 1.12, 2.1], [-6.15, 0.55, 0.76, 1.55, 1.14, 2.3], [-5.55, 0.94, 0.62, 1.82, 1.18, 2.6, 1], [-4.78, 1.14, 0.57, 2.46, 1.3, 2.8], [-4.66, 1.16, 0.57, 2.5, 1.3, 2.9], [-3.95, 1.24, 0.55, 2.62, 1.35, 3.1], [-3.82, 1.25, 0.55, 2.64, 1.35, 3.2], [-2.72, 1.3, 0.55, 2.68, 1.4, 3.3], [-2.6, 1.3, 0.55, 2.68, 1.4, 3.3],
			[-1.5, 1.28, 0.56, 2.66, 1.4, 3.3], [-1.38, 1.27, 0.57, 2.66, 1.4, 3.3], [-0.35, 1.08, 0.66, 2.6, 1.42, 3.0], [0.7, 0.6, 1.02, 2.36, 1.6, 2.5], [1.6, 0.42, 1.26, 2.2, 1.72, 2.2], [5.2, 0.23, 1.74, 2.24, 2.0, 2.0], [5.75, 0.1, 1.85, 2.2, 2.02, 2.0]]
	var levels := [0, 32, 52, 66, 76, 92, 114, 136, 157, 180] if not plain else [0, 45, 76, 92, 136, 180]
	var dress := func(i: int, s: int) -> Array:
		if i < 2 and s > (4 if not plain else 2):
			return [_black, false]
		return [_white, false] if s == (3 if not plain else 2) else [Color.WHITE, true]
	_body(rows, levels, dress, [[2, 3, 5, 9], [4, 5, 5, 7], [6, 7, 5, 7], [8, 9, 5, 7]] if not plain else [[2, 3, 3, 5], [4, 5, 3, 4], [6, 7, 3, 4], [8, 9, 3, 4]], Vector2i(1, 11))
	_body([[-3.9, 0.16, 2.45, 2.7, 2.56, 2.2], [-3.3, 0.55, 2.4, 3.05, 2.62, 2.6], [-2.2, 0.66, 2.4, 3.3, 2.65, 2.8], [-0.9, 0.62, 2.35, 3.2, 2.6, 2.8], [0.1, 0.45, 2.2, 2.9, 2.45, 2.5], [0.6, 0.3, 2.1, 2.6, 2.3, 2.2]], [0, 60, 90, 125, 155, 180] if not plain else [0, 90, 140, 180], func(_i: int, _s: int) -> Array: return [Color.WHITE, true], [], Vector2i(-1, -1), 0.0, Color.TRANSPARENT, _black)
	_is(METAL)
	_pipe(Vector3(0, 2.68, 0.1), Vector3(0, 2.8, 0.95), 0.2, _grey, true, 10)
	if not plain:
		_is(PAINT, true)
		_pipe(Vector3(0, 1.83, -5.56), Vector3(0, 2.47, -4.78), 0.035, Color.WHITE)
		_is(FIXED)
		for s: float in [-1.0, 1.0]:
			k.at_box(Vector3(s * 0.655, 2.85, -1.7), Vector3(0.015, 0.14, 0.45), _black)
			k.at_box(Vector3(s * 1.31, 1.02, -1.6), Vector3(0.012, 0.018, 1.3), _dark) # the rail of the door
	_rotors(3.25, 0.55, Vector3(-0.32, 3.95, 6.12), 1.28)
	_foil([[Vector3(0, 1.72, 4.7), Vector3(0, 1.72, 5.6), 0.16, Color.WHITE, true], [Vector3(0, 2.2, 4.85), Vector3(0, 2.2, 5.95), 0.18, Color.WHITE, true], [Vector3(0, 4.15, 5.92), Vector3(0, 4.15, 6.5), 0.12, _white, false], [Vector3(0, 4.3, 6.1), Vector3(0, 4.3, 6.48), 0.05, _white, false]], Vector3.RIGHT, 0.74, 1.0)
	_foils([[Vector3(0.15, 2.0, 3.35), Vector3(0.15, 2.0, 4.1), 0.09, Color.WHITE, true], [Vector3(1.4, 2.0, 3.45), Vector3(1.4, 2.0, 4.1), 0.06, _white, false]], Vector3.DOWN)
	_skids(-4.2, -0.5, 0.62, 0.8, _dark)
	_cockpit(Vector3(0, 1.62, -5.02), Vector2(0.7, 0.2))
	_lights(Vector3(1.42, 2.0, 3.7), Vector3(0, 4.2, 6.5), Vector3(0, 3.34, -2.0))
	_is(LAMP)
	k.at_box(Vector3(0, 0.72, -5.75), Vector3(0.16, 0.06, 0.06), _white)


## The one the army moves people with: long and low, with two turbines on its back, a rotor of four
## blades, and wheels in front and at the tail.
func _mantis() -> void:
	var rows := [[-7.5, 0.18, 1.02, 1.28, 1.14, 2.2], [-7.2, 0.58, 0.78, 1.55, 1.16, 2.5], [-6.6, 0.90, 0.62, 1.80, 1.18, 2.9, 1], [-5.82, 1.06, 0.55, 2.36, 1.28, 3.1], [-5.72, 1.07, 0.55, 2.40, 1.28, 3.1], [-4.9, 1.14, 0.52, 2.5, 1.32, 3.4], [-4.76, 1.15, 0.52, 2.52, 1.32, 3.5], [-3.4, 1.18, 0.5, 2.55, 1.36, 3.8], [-3.26, 1.18, 0.5, 2.55, 1.36, 3.8],
			[-2.0, 1.18, 0.5, 2.55, 1.36, 3.8], [-1.86, 1.18, 0.5, 2.55, 1.36, 3.8], [0.2, 1.10, 0.56, 2.52, 1.4, 3.6], [1.6, 0.74, 0.92, 2.40, 1.6, 2.9], [2.8, 0.47, 1.25, 2.28, 1.75, 2.5], [6.0, 0.29, 1.68, 2.28, 1.98, 2.3], [6.9, 0.14, 1.85, 2.26, 2.05, 2.0]]
	var levels := [0, 32, 52, 66, 76, 92, 114, 136, 157, 180] if not plain else [0, 45, 76, 92, 136, 180]
	var dress := func(i: int, s: int) -> Array:
		return [_black, false] if i < 2 and s > (5 if not plain else 2) else [Color.WHITE, true]
	_body(rows, levels, dress, [[2, 3, 5, 9], [4, 5, 5, 7], [8, 9, 5, 7]] if not plain else [[2, 3, 3, 5], [4, 5, 3, 4], [8, 9, 3, 4]], Vector2i(1, 11))
	_body([[-4.5, 0.3, 2.4, 2.66, 2.52, 2.4], [-3.9, 0.85, 2.38, 3.02, 2.62, 3.0], [-2.6, 1.02, 2.38, 3.24, 2.68, 3.2], [-0.8, 1.02, 2.36, 3.22, 2.66, 3.2], [0.9, 0.72, 2.28, 2.94, 2.55, 2.8], [1.9, 0.34, 2.2, 2.62, 2.4, 2.4]], [0, 60, 90, 125, 155, 180] if not plain else [0, 90, 140, 180], func(_i: int, _s: int) -> Array: return [Color.WHITE, true], [], Vector2i(-1, -1), 0.0, Color.TRANSPARENT, _black)
	_is(METAL)
	for s: float in [-1.0, 1.0]: # where the turbines breathe in and out
		_pipe(Vector3(s * 0.72, 2.84, 0.55), Vector3(s * 0.95, 2.9, 1.25), 0.19, MeshKit.hex("3b3d3a"), true, 10)
		if not plain:
			_is(FIXED)
			k.at_box(Vector3(s * 0.62, 2.82, -4.0), Vector3(0.18, 0.15, 0.1), _black)
			k.at_box(Vector3(s * 1.185, 1.0, -1.1), Vector3(0.012, 0.018, 1.2), _dark) # the rail of its door
			_is(METAL)
	if not plain:
		_is(PAINT, true)
		_pipe(Vector3(0, 1.81, -6.6), Vector3(0, 2.38, -5.8), 0.04, Color.WHITE)
	_rotors(3.2, 0.55, Vector3(-0.36, 4.15, 7.2), 1.62, 4)
	_foil([[Vector3(0, 1.75, 5.1), Vector3(0, 1.75, 6.7), 0.24, Color.WHITE, true], [Vector3(0, 2.3, 5.6), Vector3(0, 2.3, 7.05), 0.24, Color.WHITE, true], [Vector3(0, 4.2, 6.85), Vector3(0, 4.2, 7.6), 0.18, Color.WHITE, true], [Vector3(0, 4.4, 7.0), Vector3(0, 4.4, 7.55), 0.1, Color.WHITE, true]], Vector3.RIGHT, 0.74, 1.0)
	_foils([[Vector3(0.1, 1.92, 6.0), Vector3(0.1, 1.92, 6.95), 0.12, Color.WHITE, true], [Vector3(2.15, 1.92, 6.1), Vector3(2.15, 1.92, 6.9), 0.07, Color.WHITE, true]], Vector3.DOWN)
	for f: int in [0, 1]:
		var s := -1.0 if f == 0 else 1.0
		_leg(f, Vector3(s * 1.05, 1.0, -3.2), 0.33, 0.12, 0.07)
		_is(PAINT, true)
		_pipe(Vector3(s * 1.1, 0.72, -4.3), Vector3(s * 1.28, 0.36, -3.95), 0.05, Color.WHITE, true)
	_leg(2, Vector3(0, 1.62, 4.6), 0.2, 0.07, 0.05)
	_cockpit(Vector3(0, 1.58, -5.95), Vector2(0.7, 0.19))
	_lights(Vector3(2.16, 1.92, 6.4), Vector3(0, 4.3, 7.62), Vector3(0, 3.3, -0.9))
	_is(LAMP)
	k.at_box(Vector3(0, 0.66, -6.5), Vector3(0.16, 0.06, 0.06), _white)
