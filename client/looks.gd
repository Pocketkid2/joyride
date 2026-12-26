class_name Looks
extends RefCounted
## The meshes everything in the streets is made of, each built once.

enum { FIXED, PAINT, GLASS, HEAD, TAIL, WHEEL, SIREN_L, SIREN_R }
enum { SKIN, COAT, LEGS, HAIR, OTHER }

const SKINS: Array[Color] = [Color("f1c9a5"), Color("d9a47c"), Color("b5784f"), Color("8a5636"), Color("5b3823"), Color("e6b790")]
const COATS: Array[Color] = [Color("c9a227"), Color("34506b"), Color("7a3b36"), Color("4a5b4c"), Color("8f8b80"), Color("2b2f33"), Color("a4654a"), Color("5f7f86"), Color("d0c7b4"), Color("6b4a63")]
const TROUSERS: Array[Color] = [Color("2a3140"), Color("4b4438"), Color("23282a"), Color("5d6266"), Color("38483f")]
const HAIRS: Array[Color] = [Color("1d1714"), Color("4b2f1f"), Color("8a6236"), Color("b7a68c"), Color("6d6a66"), Color("7d3420")]

static var _cars: Array[ArrayMesh] = []
static var _person: ArrayMesh
static var _tree: ArrayMesh
static var _fir: ArrayMesh
static var _lamp: ArrayMesh
static var _crate: ArrayMesh
static var _mats := {}


static func material(shader: String) -> ShaderMaterial:
	if not _mats.has(shader):
		var m := ShaderMaterial.new()
		m.shader = load("res://client/shaders/%s.gdshader" % shader)
		_mats[shader] = m
	return _mats[shader]


## So that the last picture is gone before the engine is.
static func forget() -> void:
	_cars.clear()
	_mats.clear()
	_person = null
	_tree = null
	_fir = null
	_lamp = null
	_crate = null


# ------------------------------------------------------------ cars

static func car(model: int) -> ArrayMesh:
	if _cars.is_empty():
		for k in CarDB.COUNT:
			_cars.append(_build_car(k))
	return _cars[model]


## Side views, nose first, as height over length: 0 is the front bumper, 1 the back.
## The body, then the cabin that stands on it.
const BODIES: Array[Array] = [
	[[0.0, 0.42], [0.02, 0.66], [0.24, 0.86], [0.97, 0.92], [1.0, 0.6]], # Plover
	[[0.0, 0.4], [0.015, 0.64], [0.27, 0.8], [0.76, 0.84], [0.985, 0.8], [1.0, 0.5]], # Heron
	[[0.0, 0.45], [0.02, 0.85], [0.13, 1.08], [0.99, 1.08], [1.0, 0.5]], # Dray
	[[0.0, 0.34], [0.03, 0.5], [0.33, 0.72], [0.8, 0.82], [0.99, 0.8], [1.0, 0.45]], # Skiff
	[[0.0, 0.5], [0.015, 0.82], [0.25, 0.98], [0.62, 1.0], [0.99, 1.0], [1.0, 0.55]], # Tiller
	[[0.0, 0.42], [0.015, 0.68], [0.27, 0.84], [0.77, 0.88], [0.985, 0.84], [1.0, 0.5]], # Warden
]
const CABINS: Array[Array] = [
	[0.2, 0.36, 0.88, 0.985],
	[0.26, 0.42, 0.7, 0.86],
	[0.08, 0.24, 0.99, 0.995],
	[0.32, 0.5, 0.66, 0.92],
	[0.24, 0.36, 0.56, 0.61],
	[0.26, 0.41, 0.72, 0.87],
]


static func _build_car(m: int) -> ArrayMesh:
	var k := MeshKit.new()
	var long := CarDB.HALF_LONG[m] * 2.0
	var wide := CarDB.HALF_WIDE[m]
	var high := CarDB.HIGH[m]
	var white := Color.WHITE
	var dark := MeshKit.lin("17191b")
	var glass := MeshKit.lin("1a2429")
	var body: Array = BODIES[m]
	var z := func(t: float) -> float: return (t - 0.5) * long
	var sill := 0.24
	# The body: its outline across the width, a little narrower at the top.
	k.tag1 = Vector2(PAINT, 0)
	var ring: Array[Vector2] = [Vector2(z.call(0.02), sill)]
	for p: Array in body:
		ring.append(Vector2(z.call(p[0]), p[1]))
	ring.append(Vector2(z.call(0.98), sill))
	var w := func(y: float) -> float: return wide * (1.0 - 0.09 * smoothstep(0.55, 1.1, y)) * (0.95 if y < 0.35 else 1.0)
	for i in ring.size() - 1:
		var a := ring[i]
		var b := ring[i + 1]
		var wa: float = w.call(a.y)
		var wb: float = w.call(b.y)
		k.quad(Vector3(-wa, a.y, a.x), Vector3(-wb, b.y, b.x), Vector3(wb, b.y, b.x), Vector3(wa, a.y, a.x), white)
	for s: float in [-1.0, 1.0]:
		for i in range(1, ring.size() - 1):
			var a := Vector3(s * w.call(ring[0].y), ring[0].y, ring[0].x)
			var b := Vector3(s * w.call(ring[i].y), ring[i].y, ring[i].x)
			var c := Vector3(s * w.call(ring[i + 1].y), ring[i + 1].y, ring[i + 1].x)
			if s > 0.0:
				k.tri(a, c, b, white)
			else:
				k.tri(a, b, c, white)
	# The cabin, with glass let into it.
	var cab: Array = CABINS[m]
	var base_a := _height(body, cab[0])
	var base_b := _height(body, cab[3])
	var lo: float = w.call(base_a) * 0.97
	var up: float = wide * (0.93 if m == CarDB.DRAY else 0.78)
	var pts: Array[Vector3] = [
		Vector3(lo, base_a, z.call(cab[0])), Vector3(up, high, z.call(cab[1])), Vector3(up, high, z.call(cab[2])), Vector3(lo, base_b, z.call(cab[3]))]
	var flip := Vector3(-1, 1, 1)
	k.quad(pts[2] * flip, pts[2], pts[1], pts[1] * flip, white) # the roof
	k.quad(pts[1] * flip, pts[1], pts[0], pts[0] * flip, white)
	k.quad(pts[3] * flip, pts[3], pts[2], pts[2] * flip, white)
	k.quad(pts[3], pts[0], pts[1], pts[2], white)
	k.quad(pts[0] * flip, pts[3] * flip, pts[2] * flip, pts[1] * flip, white)
	k.tag1 = Vector2(GLASS, 0)
	_pane(k, [pts[1] * flip, pts[1], pts[0], pts[0] * flip], 0.07, 0.1, glass)
	if m != CarDB.DRAY:
		_pane(k, [pts[3] * flip, pts[3], pts[2], pts[2] * flip], 0.08, 0.14, glass)
	# Side windows; a van has them only at the front.
	var ends: Array = [[0.03, 0.3]] if m == CarDB.DRAY else ([[0.06, 0.94]] if m == CarDB.SKIFF or m == CarDB.TILLER else [[0.05, 0.5], [0.54, 0.95]])
	for e: Array in ends:
		var q: Array[Vector3] = [pts[3].lerp(pts[0], 1.0 - e[1]), pts[3].lerp(pts[0], 1.0 - e[0]), pts[2].lerp(pts[1], 1.0 - e[0]), pts[2].lerp(pts[1], 1.0 - e[1])]
		_pane(k, q, 0.03, 0.12, glass)
		_pane(k, [q[1] * flip, q[0] * flip, q[3] * flip, q[2] * flip], 0.03, 0.12, glass)
	# Lights, bumpers, plates.
	var nose: float = z.call(0.0)
	var tail: float = z.call(1.0)
	var ny: float = body[1][1] - 0.1
	var ty: float = body[body.size() - 2][1] - 0.13
	for s: float in [-1.0, 1.0]:
		k.tag1 = Vector2(HEAD, 0)
		k.at_box(Vector3(s * wide * 0.7, ny, nose + 0.05), Vector3(wide * 0.19, 0.065, 0.06), MeshKit.lin("e8e2cf"))
		k.tag1 = Vector2(TAIL, 0)
		k.at_box(Vector3(s * wide * 0.76, ty, tail - 0.04), Vector3(wide * 0.15, 0.085, 0.06), MeshKit.lin("7a1712"))
	k.tag1 = Vector2(FIXED, 0)
	k.at_box(Vector3(0, 0.36, nose + 0.02), Vector3(wide * 0.97, 0.1, 0.09), dark)
	k.at_box(Vector3(0, 0.38, tail - 0.02), Vector3(wide * 0.97, 0.1, 0.09), dark)
	k.at_box(Vector3(0, 0.27, 0), Vector3(wide * 0.93, 0.07, long * 0.46), dark)
	k.at_box(Vector3(0, 0.55, nose + 0.0), Vector3(wide * 0.42, 0.06, 0.05), dark)
	k.at_box(Vector3(0, 0.52, tail + 0.03), Vector3(0.24, 0.06, 0.02), MeshKit.lin("c8c2ac"))
	for s: float in [-1.0, 1.0]: # mirrors
		k.tag1 = Vector2(PAINT, 0)
		k.at_box(Vector3(s * (wide + 0.07), base_a + 0.12, z.call(cab[0] + 0.07)), Vector3(0.08, 0.06, 0.05), white)
	match m:
		CarDB.TILLER: # the bed: a dark hollow with a rim
			k.tag1 = Vector2(FIXED, 0)
			k.at_box(Vector3(0, 0.985, z.call(0.805)), Vector3(wide * 0.8, 0.025, long * 0.17), dark)
			k.tag1 = Vector2(PAINT, 0)
			for s: float in [-1.0, 1.0]:
				k.at_box(Vector3(s * wide * 0.88, 1.06, z.call(0.8)), Vector3(0.06, 0.08, long * 0.19), white)
			k.at_box(Vector3(0, 1.06, z.call(0.985)), Vector3(wide * 0.9, 0.08, 0.05), white)
		CarDB.SKIFF:
			k.tag1 = Vector2(PAINT, 0)
			k.at_box(Vector3(0, 0.98, z.call(0.97)), Vector3(wide * 0.86, 0.025, 0.13), white)
			for s: float in [-1.0, 1.0]:
				k.at_box(Vector3(s * wide * 0.6, 0.89, z.call(0.965)), Vector3(0.03, 0.08, 0.07), white)
		CarDB.WARDEN: # amber and blue lamps, and a stripe
			k.tag1 = Vector2(FIXED, 0)
			k.at_box(Vector3(0, high + 0.05, z.call(0.55)), Vector3(wide * 0.6, 0.04, 0.12), dark)
			k.tag1 = Vector2(SIREN_L, 0)
			k.at_box(Vector3(-wide * 0.34, high + 0.13, z.call(0.55)), Vector3(wide * 0.24, 0.06, 0.1), MeshKit.lin("a8671e"))
			k.tag1 = Vector2(SIREN_R, 0)
			k.at_box(Vector3(wide * 0.34, high + 0.13, z.call(0.55)), Vector3(wide * 0.24, 0.06, 0.1), MeshKit.lin("1f6d92"))
			k.tag1 = Vector2(FIXED, 0)
			for s: float in [-1.0, 1.0]:
				k.at_box(Vector3(s * (wide + 0.002), 0.62, 0), Vector3(0.008, 0.07, long * 0.42), MeshKit.lin("1d6c74"))
	# Wheels, each in a dark arch.
	var r := 0.33 if m != CarDB.DRAY and m != CarDB.TILLER else 0.37
	for s: float in [-1.0, 1.0]:
		for f: float in [-1.0, 1.0]:
			var axle := Vector3(s * (wide - 0.1), r, f * CarDB.BASE[m] * 0.5)
			var out := Basis(Vector3.BACK, -s * PI * 0.5) # a column's up is now outward
			k.tag1 = Vector2(FIXED, 0)
			k.tag = Vector2.ZERO
			k.column(Transform3D(out, Vector3(s * (wide - 0.12), r + 0.02, axle.z)), r + 0.075, r + 0.075, 0.127, 14, dark)
			k.tag1 = Vector2(WHEEL, wide - 0.1)
			k.tag = Vector2(axle.z, r)
			k.column(Transform3D(out, axle - Vector3(s * 0.12, 0, 0)), r, r, 0.26, 12, MeshKit.lin("111315"))
			k.column(Transform3D(out, axle + Vector3(s * 0.12, 0, 0)), r * 0.62, r * 0.55, 0.035, 5, MeshKit.lin("9aa0a2"))
	return MeshKit.to_mesh(k.arrays(), material("car"))


static func _height(body: Array, t: float) -> float:
	for i in body.size() - 1:
		if body[i + 1][0] >= t:
			return lerpf(body[i][1], body[i + 1][1], (t - body[i][0]) / maxf(body[i + 1][0] - body[i][0], 0.001))
	return body[body.size() - 1][1]


## A pane a finger's breadth in front of a four-cornered face, smaller by a share.
static func _pane(k: MeshKit, p: Array, in_u: float, in_v: float, col: Color) -> void:
	var nrm: Vector3 = ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).normalized() * 0.012
	var at := func(u: float, v: float) -> Vector3:
		return (p[0] as Vector3).lerp(p[1], u).lerp((p[3] as Vector3).lerp(p[2], u), v) + nrm
	k.quad(at.call(in_u, in_v), at.call(1.0 - in_u, in_v), at.call(1.0 - in_u, 1.0 - in_v), at.call(in_u, 1.0 - in_v), col)


# ------------------------------------------------------------ people

static func person() -> ArrayMesh:
	if _person == null:
		var k := MeshKit.new()
		var a := Color(1, 1, 1, 1)
		var shade := Color(1, 1, 1, 0.3)
		var part := func(limb: int, lower: int, stuff: int) -> void:
			k.tag1 = Vector2(limb, lower)
			k.tag = Vector2(stuff, 0)
		var pillar := func(x: float, y0: float, y1: float, r0: Vector2, r1: Vector2, z := 0.0, col := a) -> void:
			# Eight-sided, wider than deep.
			var ring := func(y: float, r: Vector2) -> Array:
				var out := []
				for m in 8:
					var t := TAU * (m + 0.5) / 8.0
					out.append(Vector3(x + cos(t) * r.x, y, z - sin(t) * r.y))
				return out
			var lo: Array = ring.call(y0, r0)
			var hi: Array = ring.call(y1, r1)
			for m in 8:
				k.quad(lo[m], lo[(m + 1) % 8], hi[(m + 1) % 8], hi[m], col)
				k.tri(Vector3(x, y1, z), hi[m], hi[(m + 1) % 8], col)
				k.tri(Vector3(x, y0, z), lo[(m + 1) % 8], lo[m], col)
		part.call(0, 0, COAT)
		pillar.call(0.0, 0.86, 1.18, Vector2(0.2, 0.135), Vector2(0.19, 0.125))
		pillar.call(0.0, 1.18, 1.41, Vector2(0.19, 0.125), Vector2(0.22, 0.135))
		pillar.call(0.0, 1.41, 1.5, Vector2(0.22, 0.135), Vector2(0.1, 0.095))
		pillar.call(0.0, 1.46, 1.53, Vector2(0.105, 0.105), Vector2(0.095, 0.1), 0.0, shade)
		part.call(1, 0, SKIN)
		pillar.call(0.0, 1.49, 1.57, Vector2(0.055, 0.06), Vector2(0.06, 0.065))
		pillar.call(0.0, 1.55, 1.63, Vector2(0.07, 0.085), Vector2(0.095, 0.11), -0.01)
		pillar.call(0.0, 1.63, 1.74, Vector2(0.095, 0.11), Vector2(0.088, 0.1), -0.01)
		k.at_box(Vector3(0, 1.635, -0.125), Vector3(0.014, 0.022, 0.02), shade)
		part.call(1, 0, HAIR)
		pillar.call(0.0, 1.71, 1.8, Vector2(0.102, 0.115), Vector2(0.06, 0.07), 0.005)
		k.at_box(Vector3(0, 1.67, 0.085), Vector3(0.09, 0.07, 0.03), a)
		for s: float in [-1.0, 1.0]:
			var arm := 2 if s < 0.0 else 3
			var leg := 4 if s < 0.0 else 5
			part.call(arm, 0, COAT)
			pillar.call(s * 0.243, 1.15, 1.47, Vector2(0.052, 0.058), Vector2(0.066, 0.07))
			part.call(arm, 1, COAT)
			pillar.call(s * 0.25, 0.93, 1.18, Vector2(0.044, 0.048), Vector2(0.052, 0.056))
			part.call(arm, 1, SKIN)
			pillar.call(s * 0.25, 0.84, 0.94, Vector2(0.034, 0.045), Vector2(0.036, 0.045))
			part.call(leg, 0, LEGS)
			pillar.call(s * 0.1, 0.47, 0.92, Vector2(0.07, 0.078), Vector2(0.098, 0.11))
			part.call(leg, 1, LEGS)
			pillar.call(s * 0.1, 0.1, 0.5, Vector2(0.056, 0.062), Vector2(0.07, 0.076))
			part.call(leg, 1, OTHER)
			k.at_box(Vector3(s * 0.1, 0.055, -0.045), Vector3(0.056, 0.055, 0.135), MeshKit.lin("1f1c1a"), Vector2(0.85, 0.8))
		# Something in the right hand. How long it is depends on the weapon in the
		# shader only by whether it is there, so all share one shape.
		part.call(6, 1, OTHER)
		var iron := MeshKit.lin("22262a")
		k.at_box(Vector3(0.25, 0.72, -0.015), Vector3(0.018, 0.13, 0.026), iron)
		k.at_box(Vector3(0.25, 0.85, 0.02), Vector3(0.016, 0.03, 0.055), iron)
		_person = MeshKit.to_mesh(k.arrays(), material("person"))
		_person.custom_aabb = AABB(Vector3(-1.2, -0.3, -1.9), Vector3(2.4, 2.6, 3.8))
	return _person


## Dress somebody by a number: the same one looks the same for everybody.
static func dress(node: MeshInstance3D, role: int, look: int) -> void:
	var h := hash(look * 7 + role)
	node.set_instance_shader_parameter("skin", SKINS[h % SKINS.size()])
	node.set_instance_shader_parameter("hair", HAIRS[(h >> 4) % HAIRS.size()])
	if role == Person.OFFICER:
		node.set_instance_shader_parameter("coat", Color("1d5a63"))
		node.set_instance_shader_parameter("legs", Color("1b2226"))
		node.set_instance_shader_parameter("hair", Color("d8a13a"))
	else:
		node.set_instance_shader_parameter("coat", COATS[(h >> 8) % COATS.size()])
		node.set_instance_shader_parameter("legs", TROUSERS[(h >> 12) % TROUSERS.size()])


# ------------------------------------------------------------ the rest

static func tree() -> ArrayMesh:
	if _tree == null:
		var k := MeshKit.new()
		k.column(Transform3D.IDENTITY, 0.045, 0.03, 0.5, 5, MeshKit.lin("4a3a2c"), false)
		k.tag1 = Vector2(0, 1)
		var leaf := MeshKit.lin("7d9464")
		k.column(Transform3D(Basis.IDENTITY, Vector3(0, 0.34, 0)), 0.17, 0.34, 0.2, 7, leaf, false)
		k.column(Transform3D(Basis(Vector3.UP, 0.3), Vector3(0, 0.54, 0)), 0.34, 0.27, 0.24, 7, leaf, false)
		k.column(Transform3D(Basis(Vector3.UP, 0.5), Vector3(0, 0.78, 0)), 0.27, 0.0, 0.22, 7, leaf)
		_tree = MeshKit.to_mesh(k.arrays(), material("prop"))
	return _tree


static func fir() -> ArrayMesh:
	if _fir == null:
		var k := MeshKit.new()
		k.column(Transform3D.IDENTITY, 0.035, 0.03, 0.25, 5, MeshKit.lin("43352a"), false)
		k.tag1 = Vector2(0, 1)
		for m in 3:
			k.column(Transform3D(Basis(Vector3.UP, m * 0.6), Vector3(0, 0.18 + m * 0.24, 0)), 0.25 - m * 0.06, 0.0, 0.42, 7, MeshKit.lin("4c6b52"))
		_fir = MeshKit.to_mesh(k.arrays(), material("prop"))
	return _fir


## Stands at the kerb and leans over the road, towards its own -Z.
static func lamp() -> ArrayMesh:
	if _lamp == null:
		var k := MeshKit.new()
		var iron := MeshKit.lin("39474a")
		k.column(Transform3D.IDENTITY, 0.09, 0.055, 6.2, 6, iron)
		k.at_box(Vector3(0, 6.2, -0.75), Vector3(0.04, 0.04, 0.8), iron)
		k.at_box(Vector3(0, 6.14, -1.5), Vector3(0.13, 0.05, 0.3), iron)
		k.tag1 = Vector2(1, 0)
		k.at_box(Vector3(0, 6.07, -1.5), Vector3(0.1, 0.025, 0.25), MeshKit.lin("e9dcc0"))
		_lamp = MeshKit.to_mesh(k.arrays(), material("prop"))
	return _lamp


static func crate() -> ArrayMesh:
	if _crate == null:
		var k := MeshKit.new()
		var wood := MeshKit.lin("a9793f")
		var strap := MeshKit.lin("2f6d74")
		k.at_box(Vector3(0, 0.32, 0), Vector3(0.42, 0.3, 0.32), wood)
		k.at_box(Vector3(0.2, 0.32, 0), Vector3(0.04, 0.31, 0.33), strap)
		k.at_box(Vector3(-0.2, 0.32, 0), Vector3(0.04, 0.31, 0.33), strap)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		_crate = MeshKit.to_mesh(k.arrays(), mat)
	return _crate
