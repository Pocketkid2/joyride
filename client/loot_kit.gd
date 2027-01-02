class_name LootKit
extends RefCounted
## What one takes somewhere, as it stands there: a briefcase, a bag, a pallet and a package out of
## a plane, and the door of a vault. Everything stands on the ground, in metres. A briefcase has
## its long side along Z, and somebody can have it in their left hand, see BodyKit.

const CHUTE_HIGH := 1.75 ## how far above its load the middle of a parachute is, in radii

const HANDLE := 0.374 ## how high the handle of a briefcase is that stands on the ground

static var _made := {}
static var _in_hand := {}
static var _chute: ArrayMesh


static func forget() -> void:
	_made.clear()
	_in_hand.clear()
	_chute = null


static func of(look: int) -> ArrayMesh:
	if not _made.has(look):
		var k := MeshKit.new()
		match look:
			Crate.BOX, Crate.TIDE:
				_case(k, look == Crate.TIDE)
			Crate.BAG:
				_bag(k)
			Crate.PALLET:
				_pallet(k)
			Crate.PARCEL:
				_parcel(k)
			Crate.SAFE:
				_vault(k)
		_made[look] = MeshKit.to_mesh(k.arrays(), Looks.material("prop"))
	return _made[look]


## A briefcase as the left hand has it that has closed round its handle: ready to go in with the arm.
static func in_hand(look: int) -> Array:
	if not _in_hand.has(look):
		var k := MeshKit.new()
		k.tag = Vector2(Looks.OTHER, 0)
		k.tag1 = Vector2(BodyKit.GUN_L, GunKit.BODY)
		_case(k, look == Crate.TIDE)
		for i in k.v.size():
			k.v[i] += GunKit.in_fist(-1.0) - Vector3(0, HANDLE, 0)
		_in_hand[look] = k.arrays()
	return _in_hand[look]


## The rim of a case: a rectangle with round corners, so far inside the largest one.
static func _rim(x: float, less: float) -> PackedVector3Array:
	const LONG := 0.232
	const HIGH := 0.335
	const LOW := 0.006
	const R := 0.034
	var out := PackedVector3Array()
	for c: Array in [[1.0, 1.0, 0], [-1.0, 1.0, 1], [-1.0, -1.0, 2], [1.0, -1.0, 3]]:
		var mid := Vector2(c[0] * (LONG - R), (HIGH + LOW) * 0.5 + c[1] * ((HIGH - LOW) * 0.5 - R))
		for i in 6:
			var d := Vector2.from_angle((c[2] + i / 5.0) * PI * 0.5) * (R - less)
			out.append(Vector3(x, mid.y + d.y, mid.x + d.x))
	return out


## Three or four corners that are seen from outside, whichever way round they are given.
static func _facing(k: MeshKit, middle: Vector3, q: Array, col: Color) -> void:
	var out := Vector3.ZERO
	for p: Vector3 in q:
		out += (p - middle) / q.size()
	if (q[1] - q[0]).cross(q[2] - q[0]).dot(out) < 0.0:
		q.reverse()
	if q.size() == 4:
		k.quad(q[0], q[1], q[2], q[3], col)
	else:
		k.tri(q[0], q[1], q[2], col)


## Leather with brass on it. Or, for what the tide brings, metal that keeps the water out.
static func _case(k: MeshKit, of_metal: bool) -> void:
	var skin := MeshKit.hex("a9b0b4" if of_metal else "5b3820")
	var edge := MeshKit.hex("7d868b" if of_metal else "3f2616")
	var seam := MeshKit.hex("2a2e31" if of_metal else "1c110a")
	var clasp := MeshKit.hex("d6dadc" if of_metal else "c79a3f")
	var grip := MeshKit.hex("1d2022" if of_metal else "3a2213")
	# From one side to the other: how far out, how far in from the rim, and its color from there on.
	var rings: Array = [[-0.060, 0.032, edge], [-0.060, 0.028, skin], [-0.060, 0.014, edge], [-0.050, 0.002, edge], [-0.044, 0.0, skin], [-0.006, 0.0, seam], [-0.004, 0.004, seam], [0.004, 0.004, seam], [0.006, 0.0, skin], [0.044, 0.0, edge], [0.050, 0.002, edge], [0.060, 0.014, skin], [0.060, 0.028, edge], [0.060, 0.032, edge]]
	var was := PackedVector3Array()
	for n in rings.size():
		var ring := _rim(rings[n][0], rings[n][1])
		if n > 0:
			for i in ring.size():
				var j := (i + 1) % ring.size()
				_facing(k, Vector3(0, 0.17, 0), [was[i], was[j], ring[j], ring[i]], rings[n - 1][2])
		was = ring
	for s: float in [-1.0, 1.0]: # both sides
		var ring := _rim(s * 0.060, 0.032)
		var mid := Vector3(s * 0.060, 0.17, 0)
		for i in ring.size():
			var j := (i + 1) % ring.size()
			_facing(k, Vector3(0, 0.17, 0), [mid, ring[i], ring[j]], skin)
		if of_metal: # grooves that make it stiff
			for z: float in [-0.13, -0.065, 0.0, 0.065, 0.13]:
				k.at_box(Vector3(s * 0.0595, 0.17, z), Vector3(0.0035, 0.125, 0.006), edge, Vector2(1.0, 0.98))
	for z: float in [-0.135, 0.135]: # what it is shut with
		k.at_box(Vector3(0, 0.336, z), Vector3(0.016, 0.004, 0.022), clasp)
		k.at_box(Vector3(0.008, 0.342, z), Vector3(0.007, 0.004, 0.012), clasp.darkened(0.15))
	for z: float in [-0.088, 0.088]: # what the handle is fixed to
		k.at_box(Vector3(0, 0.338, z), Vector3(0.011, 0.006, 0.013), clasp)
		k.box(Transform3D(Basis(Vector3.RIGHT, -signf(z) * 0.62), Vector3(0, 0.357, z * 0.84)), Vector3(0.008, 0.021, 0.007), grip)
	for i in 8:
		var a := i * TAU / 8.0
		var b := (i + 1) * TAU / 8.0
		var p := Vector3(cos(a) * 0.012, HANDLE + sin(a) * 0.009, 0)
		var q := Vector3(cos(b) * 0.012, HANDLE + sin(b) * 0.009, 0)
		var far := Vector3(0, 0, 0.066)
		var mid := Vector3(0, HANDLE, 0)
		_facing(k, mid, [p - far, q - far, q + far, p + far], grip)
		_facing(k, mid, [mid + far, p + far, q + far], grip)
		_facing(k, mid, [mid - far, p - far, q - far], grip)
	for z: float in [-0.17, 0.17]: # and its feet
		k.at_box(Vector3(0, 0.004, z), Vector3(0.03, 0.004, 0.008), seam)


## A round body lying along X, closed at both ends.
static func _roll(k: MeshKit, long: float, r: float, y: float, col: Color, flat := 0.8) -> void:
	var out: Array[PackedVector3Array] = []
	for q: Vector2 in [Vector2(-1.0, 0.0), Vector2(-0.97, 0.62), Vector2(-0.86, 0.93), Vector2(-0.4, 1.0), Vector2(0.4, 0.97), Vector2(0.86, 0.92), Vector2(0.97, 0.6), Vector2(1.0, 0.0)]:
		var ring := PackedVector3Array()
		for i in 11:
			var a := i * TAU / 10.0
			ring.append(Vector3(q.x * long, maxf(y + sin(a) * r * q.y * flat, 0.01), cos(a) * r * q.y))
		out.append(ring)
	for n in out.size() - 1:
		for i in 10:
			k.quad(out[n][i], out[n][i + 1], out[n + 1][i + 1], out[n + 1][i], col)


## A bag as one takes to the gym, full to bursting.
static func _bag(k: MeshKit) -> void:
	var cloth := MeshKit.hex("3d4a3a")
	var strap := MeshKit.hex("1d211f")
	_roll(k, 0.42, 0.21, 0.17, cloth)
	for x: float in [-0.17, 0.17]: # straps round it
		for i in 10:
			var a := i * TAU / 10.0
			var b := (i + 1) * TAU / 10.0
			var p := Vector3(x, 0.17 + sin(a) * 0.178, cos(a) * 0.218)
			var q := Vector3(x, 0.17 + sin(b) * 0.178, cos(b) * 0.218)
			if minf(p.y, q.y) > 0.0:
				k.quad(p - Vector3(0.022, 0, 0), q - Vector3(0.022, 0, 0), q + Vector3(0.022, 0, 0), p + Vector3(0.022, 0, 0), strap)
	for s: float in [-1.0, 1.0]: # and its handles
		for q: Array in [[Vector3(-0.17, 0.33, s * 0.06), Vector3(-0.09, 0.43, s * 0.04)], [Vector3(-0.09, 0.43, s * 0.04), Vector3(0.09, 0.43, s * 0.04)], [Vector3(0.09, 0.43, s * 0.04), Vector3(0.17, 0.33, s * 0.06)]]:
			var mid: Vector3 = (q[0] + q[1]) * 0.5
			var along: Vector3 = q[1] - q[0]
			k.box(Transform3D(Basis(Vector3.BACK, atan2(along.y, along.x)), mid), Vector3(along.length() * 0.5 + 0.01, 0.012, 0.02), strap)
	k.at_box(Vector3(0, 0.345, 0), Vector3(0.36, 0.006, 0.012), MeshKit.hex("9a9f98")) # the zipper


## Boxes on a pallet, under a cover and a net.
static func _pallet(k: MeshKit) -> void:
	var wood := MeshKit.hex("a3814f")
	var cover := MeshKit.hex("5a6a4a")
	var strap := MeshKit.hex("d59a2c")
	for x: float in [-0.52, 0.0, 0.52]:
		k.at_box(Vector3(x, 0.05, 0), Vector3(0.05, 0.05, 0.6), wood.darkened(0.15))
	for i in 7:
		k.at_box(Vector3(0, 0.12, -0.54 + i * 0.18), Vector3(0.6, 0.015, 0.065), wood)
	k.at_box(Vector3(0, 0.135 + 0.48, 0), Vector3(0.54, 0.48, 0.54), cover, Vector2(0.95, 0.95))
	for x: float in [-0.3, 0.0, 0.3]:
		k.at_box(Vector3(x, 0.135 + 0.484, 0), Vector3(0.025, 0.486, 0.55), strap, Vector2(1.0, 0.95))
		k.at_box(Vector3(0, 0.135 + 0.482, x), Vector3(0.548, 0.483, 0.025), strap.darkened(0.12), Vector2(0.95, 1.0))


## Wrapped against the water, with rings of foam round it so that it floats.
static func _parcel(k: MeshKit) -> void:
	var foil := MeshKit.hex("22272b")
	var float_ := MeshKit.hex("e8762c")
	k.at_box(Vector3(0, 0.26, 0), Vector3(0.38, 0.22, 0.26), foil, Vector2(0.92, 0.9))
	for x: float in [-0.24, 0.24]:
		k.at_box(Vector3(x, 0.26, 0), Vector3(0.05, 0.245, 0.3), float_, Vector2(1.0, 0.92))
	k.at_box(Vector3(0, 0.49, 0), Vector3(0.11, 0.012, 0.03), MeshKit.hex("d9d5c8"))


## A round door of steel that lies in the roof, with a wheel to open it.
static func _vault(k: MeshKit) -> void:
	var steel := MeshKit.hex("8d979c")
	var dark := MeshKit.hex("4b5357")
	var brass := MeshKit.hex("b8923f")
	k.column(Transform3D.IDENTITY, 1.12, 1.06, 0.10, 24, dark)
	k.column(Transform3D(Basis.IDENTITY, Vector3(0, 0.10, 0)), 0.92, 0.88, 0.09, 24, steel)
	k.column(Transform3D(Basis.IDENTITY, Vector3(0, 0.19, 0)), 0.56, 0.54, 0.03, 20, steel.darkened(0.12))
	for i in 12: # its bolts
		var a := i * TAU / 12.0
		k.column(Transform3D(Basis.IDENTITY, Vector3(cos(a) * 0.74, 0.19, sin(a) * 0.74)), 0.05, 0.045, 0.03, 7, brass)
	k.column(Transform3D(Basis.IDENTITY, Vector3(0, 0.22, 0)), 0.09, 0.07, 0.12, 10, brass)
	for i in 5: # the wheel
		var b := Basis(Vector3.UP, i * TAU / 5.0)
		k.box(Transform3D(b, Vector3(0, 0.31, 0) + b * Vector3(0.17, 0, 0)), Vector3(0.17, 0.014, 0.018), brass)
		k.column(Transform3D(Basis.IDENTITY, Vector3(0, 0.28, 0) + b * Vector3(0.35, 0, 0)), 0.035, 0.035, 0.06, 7, brass)
	k.box(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.14, 1.0)), Vector3(0.22, 0.06, 0.1), dark) # its hinge


## A round parachute one metre wide in all directions, its lines meeting at the load.
static func chute() -> ArrayMesh:
	if _chute != null:
		return _chute
	var k := MeshKit.new()
	const SIDES := 14
	var cols: Array[Color] = [Color("d9d3bd"), Color("c9702c")]
	var rings: Array[Vector2] = [Vector2(0.09, 0.62), Vector2(0.45, 0.55), Vector2(0.78, 0.34), Vector2(0.97, 0.08), Vector2(1.0, -0.12)] # how wide, and how high over its middle
	for i in SIDES:
		var a := i * TAU / SIDES
		var b := (i + 1) * TAU / SIDES
		var m := (a + b) * 0.5
		var col := cols[i % 2]
		for n in rings.size() - 1:
			var r0 := rings[n]
			var r1 := rings[n + 1]
			var t0 := Vector2(1, n / 5.0)
			var t1 := Vector2(1, (n + 1) / 5.0)
			var puff := 1.045 # between two seams it bulges
			var p := [Vector3(cos(a) * r0.x, r0.y, sin(a) * r0.x), Vector3(cos(m) * r0.x * puff, r0.y, sin(m) * r0.x * puff), Vector3(cos(b) * r0.x, r0.y, sin(b) * r0.x)]
			var q := [Vector3(cos(a) * r1.x, r1.y, sin(a) * r1.x), Vector3(cos(m) * r1.x * puff, r1.y, sin(m) * r1.x * puff), Vector3(cos(b) * r1.x, r1.y, sin(b) * r1.x)]
			for h in 2:
				k.quad(q[h], q[h + 1], p[h + 1], p[h], col, t1, t1, t0, t0)
				k.quad(p[h], p[h + 1], q[h + 1], q[h], col.darkened(0.25), t0, t0, t1, t1)
		var hem := Vector3(cos(a), -0.12, sin(a))
		var low := Vector3(cos(a) * 0.05, -CHUTE_HIGH + 0.02, sin(a) * 0.05)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.006
		k.quad(low - side, low + side, hem + side, hem - side, Color("55585d"))
		k.quad(low + side, low - side, hem - side, hem + side, Color("55585d"))
	_chute = MeshKit.to_mesh(k.arrays(), Looks.material("parachute"))
	return _chute


## How large the one over it is.
static func chute_size(look: int) -> float:
	return 3.4 if look == Crate.PALLET else 1.5
