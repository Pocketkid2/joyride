class_name TreeKit
extends RefCounted
## Nine kinds of trees and a boulder, each in two shapes for near by, a plain one for further off,
## and two shapes for the horizon. All are one metre high: whoever plants one scales it.
##
## These are the simple ones, for older graphics cards: see PlantKit for the others.
##
## Every cloud of leaves has a limb that ends inside it, so that nothing floats, and wood
## and leaves move in the wind as one: see client/shaders/prop.gdshader.

const FAR_KINDS := 2
const WOOD := Vector2(0, 0.8) ## what the shader is told: moves with the leaves but is none
## By kind, see Island: which of the two far shapes stands for it.
const FAR_AS: Array[int] = [0, 0, 1, 1, 0, 0, 0, 0, 0, 0]
const LEAF: Array[String] = ["6f8a45", "7f9a4a", "47644a", "3f5c40", "55683a", "9d7fb8", "6c7446", "8a7a62", "74835c", "b8a585"]
const BARK: Array[String] = ["5b4a3a", "8a7558", "5a4132", "5a4938", "4d4034", "6a5a4c", "5b4a3a", "7d6f5f", "b5a690", "b8a585"]

static var LEAVES := PackedColorArray()
static var _near: Array[ArrayMesh] = []
static var _mid: Array[ArrayMesh] = []
static var _far: Array[ArrayMesh] = []


static func prepare() -> void:
	if LEAVES.is_empty():
		var all := PackedColorArray()
		for hex in LEAF:
			all.append(MeshKit.hex(hex))
		LEAVES = all


static func forget() -> void:
	_near.clear()
	_mid.clear()
	_far.clear()


static func near(kind: int, shape: int) -> ArrayMesh:
	if Settings.real_trees:
		return PlantKit.near(kind, shape)
	if _near.is_empty():
		for n in Island.TREES:
			for s in 2:
				_near.append(_make(n, s, 0))
	return _near[kind * 2 + shape]


static func mid(kind: int, shape := 0) -> ArrayMesh:
	if Settings.real_trees:
		return PlantKit.mid(kind, shape)
	if _mid.is_empty():
		for n in Island.TREES:
			_mid.append(_make(n, 0, 1))
	return _mid[kind]


static func far(shape: int) -> ArrayMesh:
	if _far.is_empty():
		var k := MeshKit.new()
		k.tag1 = Vector2(0, 1)
		# Eight triangles, for there are tens of thousands of them: four sides that lean out
		# up to the widest part of the crown, and four that lean in again.
		var round_ones: Array[Vector3] = []
		for m in 4:
			round_ones.append(Vector3([0.44, 0.08, -0.42, -0.06][m], [0.5, 0.58, 0.46, 0.56][m], [0.06, -0.43, -0.08, 0.42][m]))
		for m in 4:
			var from := k.v.size()
			k.tri(round_ones[m], round_ones[(m + 1) % 4], Vector3(0, 1.0, 0), Color(1.02, 1.02, 1.02))
			k.tri(round_ones[(m + 1) % 4], round_ones[m], Vector3(0, -0.02, 0), Color(0.6, 0.6, 0.6))
			for n in range(from, k.v.size()): # shaded like a ball
				k.n[n] = k.n[n].lerp((k.v[n] - Vector3(0, 0.55, 0)).normalized(), 0.72).normalized()
		_far.append(MeshKit.to_mesh(k.arrays(), Looks.material("prop")))
		k = MeshKit.new()
		k.tag1 = Vector2(0, 1)
		k.column(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)), 0.2, 0.0, 0.98, 4, Color.WHITE, false)
		_far.append(MeshKit.to_mesh(k.arrays(), Looks.material("prop")))
	return _far[shape]


## Triangles of a mesh, for tests and for tables.
static func triangles(m: ArrayMesh) -> int:
	return m.surface_get_array_index_len(0) / 3


# ------------------------------------------------------------ parts

## A cloud of leaves: a ball that is not quite round, darker below.
static func _puff(k: MeshKit, at: Vector3, r: Vector3, sides: int, rings: int, col: Color, sd: int) -> void:
	var rows: Array[PackedVector3Array] = []
	for j in rings + 1:
		var row := PackedVector3Array()
		var a := PI * j / rings
		for i in sides:
			var h := hash([sd, i, j])
			var b := TAU * (i + (0.5 if j % 2 == 1 else 0.0)) / sides
			var bump := 1.0 + ((h & 255) / 255.0 - 0.5) * 0.36
			var d := Vector3(sin(a) * cos(b), -cos(a), -sin(a) * sin(b)) * bump
			if j == 0 or j == rings:
				d = Vector3(0, -1 if j == 0 else 1, 0)
			row.append(at + d * r)
		rows.append(row)
	for j in rings:
		var dark := lerpf(0.52, 1.06, float(j) / maxi(rings - 1, 1))
		var c := Color(col.r * dark, col.g * dark, col.b * dark)
		for i in sides:
			var n := (i + 1) % sides
			var off := 1 if j % 2 == 1 else 0
			var a := rows[j][i]
			var b := rows[j][n]
			var u := rows[j + 1][(i + off) % sides]
			var v := rows[j + 1][(n + off) % sides]
			var from := k.v.size()
			if j == 0:
				k.tri(a, v if off == 0 else v, u, c)
			elif j == rings - 1:
				k.tri(a, b, u, c)
			else:
				# Two triangles that zigzag round the ball.
				if off == 0:
					k.tri(a, b, u, c)
					k.tri(b, v, u, c)
				else:
					k.tri(a, b, u, c)
					k.tri(b, v, u, c)
			# Round shading: every corner looks away from the middle.
			for m in range(from, k.v.size()):
				k.n[m] = k.n[m].lerp(((k.v[m] - at) / r).normalized(), 0.72).normalized()


## Something slim and round that stands upright: `shape` is height, radius, height, ...
static func _spindle(k: MeshKit, shape: Array[float], sides: int, col: Color, sd: int) -> void:
	var rows: Array[PackedVector3Array] = []
	for j in shape.size() / 2:
		var row := PackedVector3Array()
		for i in sides:
			var h := hash([sd, i, j]) & 255
			var a := TAU * (i + 0.5 * (j % 2)) / sides
			var r := shape[j * 2 + 1] * (0.82 + h * 0.0014)
			row.append(Vector3(cos(a) * r, shape[j * 2] + (h - 128) * 0.0001 * float(shape[j * 2] < 1.0), -sin(a) * r))
		rows.append(row)
	for j in rows.size() - 1:
		var c := col * (0.7 + 0.36 * j / (rows.size() - 1))
		for i in sides:
			var n := (i + 1) % sides
			var off := j % 2
			var from := k.v.size()
			k.tri(rows[j][i], rows[j][n], rows[j + 1][(i + off) % sides], c)
			k.tri(rows[j][n], rows[j + 1][(n + off) % sides], rows[j + 1][(i + off) % sides], c)
			for m in range(from, k.v.size()):
				k.n[m] = k.n[m].lerp(Vector3(k.v[m].x, 0.02, k.v[m].z).normalized(), 0.6).normalized()


## A branch from one place to another, thinner at the end. Pieces of a trunk are cut
## level, so that each sits on the one below without a gap.
static func _limb(k: MeshKit, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: Color, level := false) -> void:
	var d := (b - a).normalized()
	var x := Vector3.LEFT
	var z := Vector3.FORWARD
	if not level:
		x = d.cross(Vector3.FORWARD if absf(d.z) < 0.8 else Vector3.RIGHT).normalized()
		z = x.cross(d)
	for i in sides:
		var p := TAU * i / sides
		var q := TAU * (i + 1) / sides
		var u := x * cos(p) + z * sin(p)
		var v := x * cos(q) + z * sin(q)
		k.quad(a + v * r0, a + u * r0, b + u * r1, b + v * r1, col)


## A blade seen from both sides.
static func _leaf(k: MeshKit, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	k.quad(a, b, c, d, col)
	k.quad(d, c, b, a, Color(col.r * 0.7, col.g * 0.7, col.b * 0.7))


static func _make(kind: int, shape: int, plain: int) -> ArrayMesh:
	return MeshKit.to_mesh(grow(kind, shape, plain).arrays(), Looks.material("prop"))


## `plain` is 0 for near by and 1 for further off.
static func grow(kind: int, shape: int, plain: int) -> MeshKit:
	prepare()
	var k := MeshKit.new()
	var bark := MeshKit.hex(BARK[kind])
	var leaf := LEAVES[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = kind * 17 + shape * 5 + 3
	var trunk := func(r: float, high: float, lean := 0.0) -> Vector3:
		k.tag1 = WOOD
		var top := Vector3(lean, high, lean * 0.4)
		if plain == 0:
			var knee := Vector3(lean * 0.25, high * 0.5, 0.0)
			_limb(k, Vector3(0, -0.06, 0), knee, r * 1.25, r * 0.85, 7, bark, true)
			_limb(k, knee, top, r * 0.85, r * 0.62, 7, bark, true)
		else:
			_limb(k, Vector3(0, -0.06, 0), top + Vector3(0, 0.12, 0), r * 1.1, r * 0.62, 4, bark, true) # well into the crown
		k.tag1 = Vector2(0, 1)
		return top
	match kind:
		Island.T_BROAD, Island.T_BLOSSOM:
			var top: Vector3 = trunk.call(0.032 if kind == Island.T_BROAD else 0.036, 0.42, 0.02 if shape == 0 else -0.04)
			if plain == 1:
				_puff(k, Vector3(0, 0.66, 0), Vector3(0.33, 0.33, 0.33), 6, 4, leaf, kind)
			else:
				var n := 6 + shape
				for m in n:
					var a := TAU * m / n + rng.randf() * 0.5
					var out := 0.19 + rng.randf() * 0.06
					var at := top + Vector3(cos(a) * out, 0.07 + rng.randf() * 0.18, sin(a) * out)
					k.tag1 = WOOD
					_limb(k, top * 0.86, at, 0.017, 0.008, 4, bark)
					k.tag1 = Vector2(0, 1)
					var r := 0.15 + rng.randf() * 0.05
					_puff(k, at + Vector3(0, 0.05, 0), Vector3(r, r * 0.82, r), 7, 5, leaf * (0.9 + rng.randf() * 0.2), m + kind * 9 + shape * 31)
				k.tag1 = WOOD
				_limb(k, top * 0.95, Vector3(top.x, 0.74, top.z), 0.018, 0.007, 4, bark)
				k.tag1 = Vector2(0, 1)
				_puff(k, Vector3(top.x, 0.8, top.z), Vector3(0.21, 0.2, 0.21), 8, 5, leaf * 1.05, 77 + shape)
		Island.T_OAK: # broad and low, with heavy limbs
			var top: Vector3 = trunk.call(0.05, 0.3, 0.05 if shape == 0 else -0.05)
			if plain == 1:
				_puff(k, Vector3(0, 0.64, 0), Vector3(0.52, 0.32, 0.5), 7, 4, leaf, kind)
			else:
				for m in 7:
					var a := TAU * m / 7.0 + rng.randf() * 0.6
					var out := 0.27 + rng.randf() * 0.12
					var at := top + Vector3(cos(a) * out, 0.14 + rng.randf() * 0.16, sin(a) * out)
					k.tag1 = WOOD
					_limb(k, top * 0.9, at, 0.028, 0.011, 5, bark)
					k.tag1 = Vector2(0, 1)
					var r := 0.18 + rng.randf() * 0.05
					_puff(k, at + Vector3(0, 0.06, 0), Vector3(r * 1.12, r * 0.72, r * 1.12), 8, 5, leaf * (0.86 + rng.randf() * 0.24), m + 50 + shape * 13)
				k.tag1 = WOOD
				_limb(k, top * 0.95, Vector3(top.x, 0.72, top.z), 0.028, 0.01, 5, bark)
				k.tag1 = Vector2(0, 1)
				_puff(k, Vector3(top.x, 0.78, top.z), Vector3(0.3, 0.2, 0.3), 8, 5, leaf * 1.08, 91 + shape)
		Island.T_PALM:
			k.tag1 = WOOD
			var bend := 0.05 if shape == 0 else -0.09
			var last := Vector3(0, -0.03, 0)
			var parts := 5 if plain == 0 else 2
			for m in parts:
				var t := float(m + 1) / parts
				var here := Vector3(bend * t * t, 0.88 * t, 0)
				_limb(k, last, here, 0.021 - 0.008 * (t - 1.0 / parts), 0.021 - 0.008 * t, 6 if plain == 0 else 3, bark * (1.0 if m % 2 == 0 else 0.86), true)
				last = here
			k.tag1 = Vector2(0, 1)
			var n := 13 if plain == 0 else 7
			if plain == 0: # dry fronds that hang down
				_puff(k, last - Vector3(0, 0.045, 0), Vector3(0.045, 0.07, 0.045), 6, 3, MeshKit.hex("9a8458"), 4)
			for m in n:
				var a := TAU * m / n + rng.randf() * 0.2
				var rise := 0.09 - 0.1 * (m % 3) * 0.5
				var out := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-out.z, 0, out.x)
				var p0 := last
				var p1 := last + out * 0.12 + Vector3(0, rise, 0)
				var p2 := last + out * 0.235 + Vector3(0, rise * 0.5 - 0.035, 0)
				var p3 := last + out * 0.29 + Vector3(0, rise * 0.2 - 0.14, 0)
				var col := leaf * (0.82 + rng.randf() * 0.35)
				for s: float in [-1.0, 1.0]: # each half of a frond droops from its rib
					var w := side * s * 0.042
					var low := Vector3(0, -0.022, 0)
					if s > 0.0:
						_leaf(k, p0, p1, p1 + w + low, p0 + w * 0.3, col)
						_leaf(k, p1, p2, p2 + w * 0.85 + low, p1 + w + low, col)
						if plain == 0:
							_leaf(k, p2, p3, p3 + w * 0.15, p2 + w * 0.85 + low, col * 0.92)
					elif plain == 0:
						_leaf(k, p1, p0, p0 + w * 0.3, p1 + w + low, col)
						_leaf(k, p2, p1, p1 + w + low, p2 + w * 0.85 + low, col)
						_leaf(k, p3, p2, p2 + w * 0.85 + low, p3 + w * 0.15, col * 0.92)
		Island.T_PINE:
			trunk.call(0.02, 0.9 if plain == 0 else 0.3)
			var tiers := 7 if plain == 0 else 3
			for m in tiers:
				var t := float(m) / tiers
				var r := lerpf(0.2 + 0.02 * shape, 0.05, pow(t, 0.9))
				var y := lerpf(0.16 + 0.05 * shape, 0.86, t)
				var high := 0.24 if plain == 0 else 0.42
				var sides := 10 if plain == 0 else 6
				var turn := m * 0.7 + shape
				var c := leaf * (0.78 + 0.32 * t)
				var tip := Vector3(0, minf(y + high, 1.0), 0)
				for i in sides: # boughs that stick out, every other one shorter
					var a := TAU * i / sides + turn
					var b := TAU * (i + 1) / sides + turn
					var ra := r * (1.0 if i % 2 == 0 else 0.72)
					var rb := r * (1.0 if i % 2 == 1 else 0.72)
					var pa := Vector3(cos(a) * ra, y - (0.03 if i % 2 == 0 else 0.0), -sin(a) * ra)
					var pb := Vector3(cos(b) * rb, y - (0.03 if i % 2 == 1 else 0.0), -sin(b) * rb)
					k.tri(pa, pb, tip, c)
					if plain == 0:
						k.tri(pb, pa, Vector3(0, y + 0.05, 0), c * 0.45)
		Island.T_CYPRESS:
			trunk.call(0.018, 0.14)
			if plain == 0:
				_spindle(k, [0.05, 0.025, 0.12, 0.066, 0.24, 0.088, 0.4, 0.095, 0.56, 0.086, 0.72, 0.066, 0.87, 0.036, 1.0, 0.0], 10, leaf, 31 + shape)
			else:
				_spindle(k, [0.05, 0.05, 0.35, 0.1, 0.7, 0.07, 1.0, 0.0], 5, leaf, 31)
		Island.T_BUSH:
			k.tag1 = Vector2(0, 0.32)
			if plain == 1:
				_puff(k, Vector3(0, 0.27, 0), Vector3(0.62, 0.66, 0.62), 6, 3, leaf, 5) # its widest part just above the ground
			else:
				for m in 4 + shape:
					var a := TAU * m / (4.0 + shape)
					var r := 0.36 + rng.randf() * 0.16
					_puff(k, Vector3(cos(a) * 0.33, r * 0.6, sin(a) * 0.33), Vector3(r, r * 0.95, r), 7, 4, leaf * (0.85 + rng.randf() * 0.3), m + shape * 7)
		Island.T_GUM: # tall and airy, on pale trunks that part low down
			k.tag1 = WOOD
			var fork := Vector3(0.012 if shape == 0 else -0.02, 0.24, 0.01)
			_limb(k, Vector3(0, -0.03, 0), fork, 0.03, 0.023, 7 if plain == 0 else 4, bark, true)
			if plain == 1:
				_limb(k, fork, Vector3(0.02, 0.6, 0), 0.02, 0.012, 3, bark)
				_limb(k, Vector3(0.015, 0.4, 0), Vector3(-0.07, 0.5, -0.04), 0.012, 0.005, 3, bark)
				k.tag1 = Vector2(0, 1)
				_puff(k, Vector3(0.03, 0.72, 0.02), Vector3(0.2, 0.28, 0.19), 6, 4, leaf, 5)
				_puff(k, Vector3(-0.08, 0.5, -0.05), Vector3(0.13, 0.12, 0.13), 5, 3, leaf * 0.9, 6)
			else:
				var arms := 4 + shape
				for m in arms:
					var a := TAU * m / arms + rng.randf() * 0.7
					var out := 0.07 + rng.randf() * 0.1
					var high := lerpf(0.52, 0.8, float(m) / (arms - 1))
					var knee := fork + Vector3(cos(a) * out * 0.45, (high - 0.24) * 0.55, sin(a) * out * 0.45)
					var end := Vector3(cos(a) * out, high, sin(a) * out)
					var twig := knee + Vector3(cos(a) * 0.1, 0.05 + rng.randf() * 0.06, sin(a) * 0.1)
					k.tag1 = WOOD
					_limb(k, fork, knee, 0.017, 0.012, 5, bark)
					_limb(k, knee, end, 0.012, 0.005, 4, bark * 0.92)
					_limb(k, knee, twig, 0.009, 0.004, 3, bark * 0.92)
					k.tag1 = Vector2(0, 1)
					var r := 0.085 + rng.randf() * 0.035
					_puff(k, end + Vector3(0, 0.05, 0), Vector3(r * 1.15, r * 1.25, r * 1.15), 7, 5, leaf * (0.88 + rng.randf() * 0.24), m + 60 + shape * 11)
					_puff(k, twig, Vector3(r * 0.85, r * 0.75, r * 0.85), 6, 4, leaf * (0.8 + rng.randf() * 0.2), m + 90 + shape * 11)
				k.tag1 = WOOD
				_limb(k, fork, Vector3(0.0, 0.88, 0.0), 0.015, 0.004, 4, bark * 0.96)
				k.tag1 = Vector2(0, 1)
				_puff(k, Vector3(0.0, 0.9, 0.0), Vector3(0.1, 0.1, 0.1), 7, 4, leaf * 1.06, 99 + shape)
		Island.T_BOULDER: # sandstone, half of it in the ground
			k.tag1 = Vector2.ZERO
			_puff(k, Vector3(0, 0.36, 0), Vector3(0.72, 0.64, 0.56) if shape == 0 else Vector3(0.6, 0.66, 0.68), 7 if plain == 0 else 5, 4 if plain == 0 else 3, leaf * 1.05, 7 + shape * 3)
			if plain == 0:
				_puff(k, Vector3(0.55, 0.1, 0.35) if shape == 0 else Vector3(-0.6, 0.08, 0.3), Vector3(0.34, 0.3, 0.3), 6, 3, leaf * 0.94, 21 + shape)
		_: # dead
			var top: Vector3 = trunk.call(0.024, 0.55, 0.05)
			k.tag1 = WOOD
			for m in (8 if plain == 0 else 3):
				var a := TAU * m / 8.0 * (1.0 if plain == 0 else 2.6) + rng.randf()
				var from := top * lerpf(0.55, 1.0, rng.randf())
				var to := from + Vector3(cos(a) * 0.2, 0.16 + rng.randf() * 0.24, sin(a) * 0.2)
				_limb(k, from, to, 0.012, 0.003, 4 if plain == 0 else 3, bark)
				if plain == 0:
					_limb(k, from.lerp(to, 0.55), from.lerp(to, 0.55) + Vector3(sin(a) * 0.12, 0.13, cos(a) * 0.1), 0.006, 0.002, 3, bark)
	return k
