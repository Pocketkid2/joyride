class_name BodyKit
extends RefCounted
## What people look like, see Outfit for who wears what; most colours come on top, see
## Looks.dress. Each of them is one mesh in two
## shapes, one for near by and a plain one for further off, and each stands upright with
## hanging arms. person.gdshader bends them.
##
## All lengths are metres on somebody of 1.78 m, who looks along -Z with the feet at 0.

## What part of the body a corner belongs to: the first of its first pair of numbers. The
## second is how much of the lower half of that limb it is, so that knees and elbows are
## bent like cloth and not like a hinge.
enum { TORSO, HEAD, ARM_L, ARM_R, LEG_L, LEG_R, GUN, GUN_L }

# Where the joints are on somebody who stands upright; person.gdshader has the same.
const HIP := Vector3(0.092, 0.93, 0.0)
const SHOULDER := Vector3(0.185, 1.44, 0.0)
const KNEE := 0.49
const ANKLE := 0.09
const ELBOW := 1.155
const WRIST := 0.895
const KNUCKLES := 0.8

## Height, half the width, and how far it goes forward and back.
const _HEAD: Array[Vector4] = [
	Vector4(1.536, 0.026, 0.050, 0.020), Vector4(1.550, 0.041, 0.081, 0.035), Vector4(1.567, 0.051, 0.093, 0.046),
	Vector4(1.590, 0.059, 0.094, 0.060), Vector4(1.612, 0.065, 0.095, 0.074), Vector4(1.636, 0.070, 0.093, 0.086),
	Vector4(1.660, 0.0735, 0.090, 0.094), Vector4(1.681, 0.0755, 0.095, 0.099), Vector4(1.705, 0.077, 0.096, 0.101),
	Vector4(1.730, 0.075, 0.091, 0.099), Vector4(1.754, 0.066, 0.078, 0.088), Vector4(1.772, 0.049, 0.057, 0.066),
	Vector4(1.782, 0.026, 0.030, 0.035), Vector4(1.785, 0.002, 0.002, 0.002)]
const _BACK := 0.008 ## the middle of the skull is a little behind the spine

const _MAN: Array[Vector4] = [
	Vector4(0.905, 0.178, 0.118, 0.133), Vector4(0.93, 0.177, 0.116, 0.133), Vector4(0.98, 0.172, 0.113, 0.126), Vector4(1.04, 0.164, 0.110, 0.113),
	Vector4(1.10, 0.159, 0.111, 0.104), Vector4(1.17, 0.163, 0.116, 0.106), Vector4(1.25, 0.174, 0.124, 0.114),
	Vector4(1.32, 0.184, 0.126, 0.121), Vector4(1.38, 0.191, 0.118, 0.122), Vector4(1.42, 0.190, 0.103, 0.114),
	Vector4(1.448, 0.176, 0.086, 0.099), Vector4(1.470, 0.140, 0.073, 0.087), Vector4(1.488, 0.098, 0.066, 0.079), Vector4(1.505, 0.069, 0.060, 0.071)]
const _WOMAN: Array[Vector4] = [
	Vector4(0.905, 0.180, 0.112, 0.138), Vector4(0.93, 0.179, 0.111, 0.139), Vector4(0.98, 0.171, 0.107, 0.128), Vector4(1.04, 0.151, 0.100, 0.107),
	Vector4(1.10, 0.139, 0.098, 0.096), Vector4(1.17, 0.143, 0.105, 0.097), Vector4(1.25, 0.154, 0.125, 0.104),
	Vector4(1.32, 0.163, 0.125, 0.110), Vector4(1.38, 0.169, 0.109, 0.111), Vector4(1.42, 0.168, 0.095, 0.104),
	Vector4(1.448, 0.154, 0.080, 0.092), Vector4(1.470, 0.124, 0.069, 0.081), Vector4(1.488, 0.088, 0.062, 0.073), Vector4(1.505, 0.064, 0.056, 0.066)]
const _PELVIS: Array[Vector4] = [
	Vector4(0.795, 0.02, 0.02, 0.03), Vector4(0.805, 0.105, 0.075, 0.100), Vector4(0.84, 0.148, 0.097, 0.122), Vector4(0.90, 0.167, 0.108, 0.130),
	Vector4(0.95, 0.167, 0.108, 0.126), Vector4(1.0, 0.160, 0.105, 0.117), Vector4(1.03, 0.150, 0.098, 0.105)]
const _LEG: Array[Vector4] = [
	Vector4(0.965, 0.050, 0.060, 0.070), Vector4(0.92, 0.080, 0.097, 0.108), Vector4(0.86, 0.088, 0.100, 0.108), Vector4(0.78, 0.083, 0.094, 0.098),
	Vector4(0.68, 0.073, 0.083, 0.083), Vector4(0.58, 0.064, 0.071, 0.068), Vector4(0.53, 0.060, 0.068, 0.061), Vector4(0.49, 0.058, 0.067, 0.058),
	Vector4(0.45, 0.056, 0.061, 0.061), Vector4(0.38, 0.055, 0.055, 0.069), Vector4(0.30, 0.052, 0.051, 0.068), Vector4(0.20, 0.048, 0.049, 0.060),
	Vector4(0.12, 0.047, 0.056, 0.060), Vector4(0.075, 0.050, 0.064, 0.064), Vector4(0.07, 0.040, 0.05, 0.05)]
const _SLEEVE: Array[Vector4] = [
	Vector4(1.477, 0.006, 0.008, 0.008), Vector4(1.471, 0.026, 0.030, 0.031), Vector4(1.455, 0.042, 0.047, 0.048), Vector4(1.425, 0.052, 0.057, 0.058),
	Vector4(1.385, 0.055, 0.058, 0.060), Vector4(1.33, 0.052, 0.055, 0.056), Vector4(1.27, 0.048, 0.051, 0.052), Vector4(1.21, 0.045, 0.047, 0.050),
	Vector4(1.18, 0.044, 0.045, 0.050), Vector4(1.155, 0.043, 0.044, 0.049), Vector4(1.13, 0.043, 0.044, 0.046), Vector4(1.10, 0.042, 0.044, 0.043),
	Vector4(1.04, 0.040, 0.042, 0.041), Vector4(0.97, 0.035, 0.038, 0.037), Vector4(0.915, 0.031, 0.036, 0.035), Vector4(0.908, 0.022, 0.026, 0.025)]
const _BARE: Array[Vector4] = [
	Vector4(1.35, 0.043, 0.046, 0.047), Vector4(1.27, 0.044, 0.047, 0.047), Vector4(1.21, 0.040, 0.043, 0.043), Vector4(1.18, 0.038, 0.041, 0.043),
	Vector4(1.155, 0.037, 0.040, 0.043), Vector4(1.13, 0.039, 0.041, 0.042), Vector4(1.10, 0.040, 0.042, 0.041), Vector4(1.04, 0.036, 0.038, 0.037),
	Vector4(0.97, 0.029, 0.032, 0.031), Vector4(0.91, 0.023, 0.029, 0.027), Vector4(0.89, 0.019, 0.026, 0.024)]
const _PALM: Array[Vector4] = [
	Vector4(0.925, 0.021, 0.027, 0.025), Vector4(0.89, 0.018, 0.031, 0.028), Vector4(0.86, 0.017, 0.039, 0.033), Vector4(0.83, 0.016, 0.043, 0.037),
	Vector4(0.80, 0.014, 0.043, 0.038), Vector4(0.788, 0.007, 0.036, 0.032)]
## Along the foot: how far back, half the width, how high.
const _SHOE: Array[Vector3] = [
	Vector3(0.080, 0.010, 0.030), Vector3(0.074, 0.029, 0.066), Vector3(0.045, 0.036, 0.084), Vector3(0.0, 0.037, 0.090), Vector3(-0.04, 0.040, 0.079),
	Vector3(-0.08, 0.045, 0.060), Vector3(-0.12, 0.046, 0.049), Vector3(-0.155, 0.037, 0.040), Vector3(-0.176, 0.013, 0.026)]

static var _bodies := {} ## arrays of those that have been seen, by what they look like
static var _meshes := {} ## the same with a weapon in their hand
static var _packs := {} ## a parachute on the back, for the two shapes
static var _seated := {} ## by who and whether they drive: arrays, round the place where they sit

var k := MeshKit.new()
var _fine := true ## the shape for near by
var _woman := false
var _hidden := false ## only what one sees of them through the windows of a car
var _round := 16 ## sides of a body, and of a limb
var _limb := 10


static func forget() -> void:
	_bodies.clear()
	_meshes.clear()
	_seated.clear()


## Somebody with that in their hand, see WeaponDB. Each is made when first seen.
static func mesh(who: int, plain := false, weapon := 0) -> ArrayMesh:
	return mesh_of(Outfit.like(who), plain, weapon)


static func mesh_of(o: Outfit, plain := false, weapon := 0, left := false, pack := false) -> ArrayMesh:
	var key := o.sex | roundi(o.stout * 20.0) << 1 | o.above << 6 | o.below << 9 | o.hair << 11 | int(o.beard) << 15 | o.shoes << 16 | int(plain) << 20 | o.hat << 21 | (o.hat_tint if o.hat != Outfit.NO_HAT else 0) << 23
	var armed := key | weapon << 28 | int(left) << 32 | int(pack) << 33
	if not _meshes.has(armed):
		if not _bodies.has(key):
			_bodies[key] = BodyKit.new().build(o, plain)
		var a: Array = _bodies[key]
		if weapon != WeaponDB.FISTS:
			a = _with(a, GunKit.in_hand(weapon, left), GunKit.LEAN[weapon])
		if pack:
			a = _with(a, _pack(o), 1.0)
		var m := MeshKit.to_mesh(a, Looks.material("person"))
		# As far as a stretched arm or somebody who lies there can get.
		m.custom_aabb = AABB(Vector3(-1.4, -0.5, -2.1), Vector3(2.8, 2.9, 4.2))
		_meshes[armed] = m
	return _meshes[armed]


## A body and what it holds as one. The shader finds the way to slide a bolt by how far the
## grip leans, which is said where the shade is.
static func _with(body: Array, thing: Array, lean: float) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var cols: PackedColorArray = (thing[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
	for i in cols.size():
		cols[i].a = lean
	for part: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		out[part] = body[part].duplicate()
		out[part].append_array(cols if part == Mesh.ARRAY_COLOR else thing[part])
	var idx: PackedInt32Array = (thing[Mesh.ARRAY_INDEX] as PackedInt32Array).duplicate()
	var from: int = body[Mesh.ARRAY_VERTEX].size()
	for i in idx.size():
		idx[i] += from
	out[Mesh.ARRAY_INDEX] = body[Mesh.ARRAY_INDEX].duplicate()
	out[Mesh.ARRAY_INDEX].append_array(idx)
	return out


## A parachute as it is worn: the bag on the back, and the straps over the shoulders and
## across the chest.
static func _pack(o: Outfit) -> Array:
	var key := o.sex | roundi(o.stout * 20.0) << 1
	if _packs.has(key):
		return _packs[key]
	var kit := BodyKit.new()
	var k := kit.k
	k.tag1 = Vector2(TORSO, 0)
	k.tag = Vector2(Looks.OTHER, 0)
	var black := Color("1d2024")
	var red := Color("b5342a")
	var rows := _WOMAN if o.sex == Outfit.WOMAN else _MAN
	# How far the chest or the back is from the middle there.
	var skin := func(y: float, x: float, front: bool) -> float:
		var r := rows[-1]
		for i in rows.size() - 1:
			if y >= rows[i].x and y <= rows[i + 1].x:
				r = rows[i].lerp(rows[i + 1], (y - rows[i].x) / (rows[i + 1].x - rows[i].x))
		var bell := o.stout * exp(-pow((y - 1.06) / 0.16, 2.0))
		var wide := r.y + bell * 0.045 + 0.014
		var deep := (r.z + bell * 0.085 if front else r.w + bell * 0.022) + 0.014
		var c := pow(minf(x / wide, 0.98), 1.4)
		return deep * pow(maxf(1.0 - c * c, 0.0), 0.36)
	var back: float = maxf(skin.call(1.38, 0.0, false), skin.call(1.12, 0.0, false)) - 0.012
	k.at_box(Vector3(0, 1.335, back + 0.055), Vector3(0.150, 0.115, 0.055), black, Vector2(0.86, 0.72))
	k.at_box(Vector3(0, 1.140, back + 0.064), Vector3(0.148, 0.095, 0.064), black)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, 1.335, back + 0.107)), Vector3(0.095, 0.075, 0.006), red)
	k.at_box(Vector3(0, 1.140, back + 0.131), Vector3(0.100, 0.060, 0.005), black.lightened(0.12))
	k.at_box(Vector3(0.165, 1.085, back + 0.045), Vector3(0.018, 0.012, 0.030), Color("d9b13a")) # what one pulls
	for s: float in [-1.0, 1.0]:
		var way := PackedVector3Array()
		for y: float in [1.02, 1.12, 1.22, 1.32, 1.40, 1.445]:
			way.append(Vector3(s * lerpf(0.118, 0.098, (y - 1.02) / 0.42), y, -skin.call(y, 0.11, true) - 0.006))
		way.append(Vector3(s * 0.098, 1.492, -0.02))
		way.append(Vector3(s * 0.098, 1.488, 0.05))
		way.append(Vector3(s * 0.098, 1.440, back + 0.03))
		for i in way.size() - 1:
			var a := way[i]
			var b := way[i + 1]
			var x := Vector3(0.021, 0, 0)
			var out := x.cross(b - a).normalized() * -0.004
			if out.dot((a + b) * 0.5 - Vector3(0, 1.25, 0)) < 0.0:
				out = -out
			if x.cross(b - a).dot(out) > 0.0:
				k.quad(a - x + out, a + x + out, b + x + out, b - x + out, black.lightened(0.06))
			else:
				k.quad(a + x + out, a - x + out, b - x + out, b + x + out, black.lightened(0.06))
	for y: float in [1.03, 1.30]: # round the hips, and across the chest
		var half := 0.118 if y < 1.1 else 0.103
		var z: float = -skin.call(y, 0.03, true) - 0.012
		k.at_box(Vector3(0, y, z), Vector3(half, 0.014, 0.004), black)
		k.at_box(Vector3(0, y, z - 0.005), Vector3(0.024, 0.018, 0.004), Color("8d9094"))
	_packs[key] = k.arrays()
	return _packs[key]


## Somebody who sits in a car, for the cars nobody plays in: the plain shape without what
## no window shows, bent once and for all.
static func seated(who_: int, seat: int) -> Array:
	var key := who_ * 4 + seat
	if not _seated.has(key):
		var kit := BodyKit.new()
		kit._hidden = true
		var a := kit.build(Outfit.like(who_), true)
		var pose := BodyMoves.sitting(CarDB.PLOVER, seat)
		_bend(a, pose)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var off := CarKit.seat_at(CarDB.PLOVER, seat)
		for i in v.size():
			v[i] -= off
		a[Mesh.ARRAY_VERTEX] = v
		_seated[key] = a
	return _seated[key]


## What person.gdshader does to somebody who does not move, for good.
static func _bend(a: Array, p: BodyMoves.Pose) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var pelvis := Vector3(0, BodyMoves.HIPS, 0)
	var waist := Vector3(0, 1.05, 0)
	var neck := Vector3(0, 1.50, 0)
	var low := Basis(Vector3.RIGHT, -p.chest.x * 0.45)
	var high := Basis(Vector3.RIGHT, -p.chest.x)
	var look := Basis(Vector3.RIGHT, -p.chest.x * 0.35 - p.chest.w)
	var at_waist := p.at + low * (waist - pelvis)
	var bones := {}
	for limb: int in [ARM_L, ARM_R, LEG_L, LEG_R]:
		var s := -1.0 if limb in [ARM_L, LEG_L] else 1.0
		if limb in [ARM_L, ARM_R]:
			var from := at_waist + high * (Vector3(s * SHOULDER.x, SHOULDER.y, 0) - waist)
			bones[limb] = _reach(from, p.hand_l if s < 0.0 else p.hand_r, Vector3(s * 0.55, -0.75, 0.35), SHOULDER.y - ELBOW, ELBOW - WRIST, -1.0)
		else:
			var from := p.at + low * (Vector3(s * HIP.x, HIP.y, 0) - pelvis)
			bones[limb] = _reach(from, p.foot_l if s < 0.0 else p.foot_r, Vector3(s * 0.06, 0.12, -1.0), HIP.y - KNEE, KNEE - ANKLE, 1.0)
	for i in v.size():
		var limb := int(uv[i].x + 0.5)
		var w := uv[i].y
		if limb in bones:
			var b: Array = bones[limb]
			var arm := limb == ARM_L or limb == ARM_R
			var s := -1.0 if limb in [ARM_L, LEG_L] else 1.0
			var x := s * (SHOULDER.x if arm else HIP.x)
			var one: Vector3 = (b[1] as Basis) * (v[i] - Vector3(x, SHOULDER.y if arm else HIP.y, 0)) + b[0]
			var two: Vector3 = (b[2] as Basis) * (v[i] - Vector3(x, ELBOW if arm else KNEE, 0)) + b[3]
			v[i] = one.lerp(two, w)
			n[i] = ((b[1] as Basis) * n[i]).lerp((b[2] as Basis) * n[i], w).normalized()
			continue
		var up := 1.0 if limb == HEAD else smoothstep(0.97, 1.24, v[i].y)
		var q := (p.at + low * (v[i] - pelvis)).lerp(at_waist + high * (v[i] - waist), up)
		var m := (low * n[i]).lerp(high * n[i], up)
		if limb == HEAD:
			q = q.lerp(at_waist + high * (neck - waist) + look * (v[i] - neck), w)
			m = m.lerp(look * n[i], w)
		v[i] = q
		n[i] = m.normalized()
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n


## Two bones that reach for a place: where they begin, how each is turned, and the joint
## between them.
static func _reach(from: Vector3, to: Vector3, pole: Vector3, l1: float, l2: float, sign_: float) -> Array:
	var d := to - from
	var far := clampf(d.length(), 0.16, (l1 + l2) * 0.997)
	d = d.normalized()
	to = from + d * far
	var c := (l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far)
	var o := (pole - d * d.dot(pole)).normalized()
	var mid := from + (d * c + o * sqrt(maxf(1.0 - c * c, 0.0))) * l1
	var x := d.cross(o) * sign_
	var y1 := (from - mid) / l1
	var y2 := (mid - to) / l2
	return [from, Basis(x, y1, x.cross(y1)), Basis(x, y2, x.cross(y2)), mid]


func build(o: Outfit, plain: bool) -> Array:
	_fine = not plain
	_round = 8 if plain else 16
	_limb = 6 if plain else 10
	_woman = o.sex == Outfit.WOMAN
	_trunk(o.stout, o.above)
	_legs(o.below, Outfit.SHOES[o.shoes][1])
	_arms(o.above)
	_head(o)
	return k.arrays()


# ------------------------------------------------------------ the tools

## A ring round a limb at a height, wider than deep and a little square if one likes.
func _ring(y: float, x: float, front: float, back: float, at := Vector2.ZERO, sides := _round, square := 1.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in sides:
		var a := TAU * i / sides
		var c := cos(a)
		var s := sin(a)
		if square != 1.0:
			c = signf(c) * pow(absf(c), square)
			s = signf(s) * pow(absf(s), square)
		out.append(Vector3(at.x + c * x, y, at.y + s * (back if s > 0.0 else front)))
	return out


## A skin over rings, whichever way they go. `lower` and `last` say for each ring how
## much it belongs to the lower half of the limb, and to the hand or the foot.
func _skin(rings: Array[PackedVector3Array], limb: int, stuff: int, col := Color.WHITE, lower := PackedFloat32Array(), last := PackedFloat32Array()) -> void:
	var n := rings[0].size()
	var from := k.v.size()
	var normals := PackedVector3Array()
	var out := 0.0
	for j in rings.size():
		var mid := Vector3.ZERO
		for q in rings[j]:
			mid += q / n
		for i in n:
			var round_ := rings[j][(i + 1) % n] - rings[j][(i + n - 1) % n]
			var along := rings[mini(j + 1, rings.size() - 1)][i] - rings[maxi(j - 1, 0)][i]
			var nrm := round_.cross(along)
			if nrm.length_squared() < 1e-12: # a tip
				nrm = Vector3.ZERO
			nrm = nrm.normalized()
			out += nrm.dot(rings[j][i] - mid)
			normals.append(nrm)
	var turned := signf(out)
	for j in rings.size():
		var tip := (rings[mini(j + 1, rings.size() - 1)][0] - rings[maxi(j - 1, 0)][0]).normalized() * (1.0 if j > 0 else -1.0)
		for i in n:
			var nrm := normals[j * n + i] * turned
			k.v.append(rings[j][i])
			k.n.append(nrm if nrm != Vector3.ZERO else tip)
			k.c.append(col)
			k.uv.append(Vector2(limb, lower[j] if j < lower.size() else 0.0))
			k.uv2.append(Vector2(stuff, last[j] if j < last.size() else 0.0))
	for j in rings.size() - 1:
		for i in n:
			var a := from + j * n + i
			var b := from + j * n + (i + 1) % n
			var c := a + n
			var d := b + n
			if turned > 0.0:
				k.idx.append_array(PackedInt32Array([a, c, b, b, c, d]))
			else:
				k.idx.append_array(PackedInt32Array([a, b, c, b, d, c]))


## The rows of one of the tables above; far away every other one will do.
func _rows(of: Array[Vector4]) -> Array[Vector4]:
	if _fine:
		return of
	var out: Array[Vector4] = []
	for i in of.size():
		if i % 2 == 0 or i == of.size() - 1:
			out.append(of[i])
	return out


static func _ease(from: float, to: float, x: float) -> float:
	return smoothstep(from, to, x)


# ------------------------------------------------------------ the body

func _trunk(stout: float, wears: int) -> void:
	var rows := _rows(_WOMAN if _woman else _MAN)
	var hem: float = {Outfit.TEE: 0.93, Outfit.VEST: 0.93, Outfit.JACKET: 0.905, Outfit.SHIRT: 0.92, Outfit.HOODIE: 0.92, Outfit.SUIT: 0.84, Outfit.UNIFORM: 0.97, Outfit.APRON: 0.93}[wears]
	var loose: float = {Outfit.TEE: 0.004, Outfit.VEST: 0.002, Outfit.JACKET: 0.012, Outfit.SHIRT: 0.004, Outfit.HOODIE: 0.014, Outfit.SUIT: 0.010, Outfit.UNIFORM: 0.0, Outfit.APRON: 0.004}[wears]
	var rings: Array[PackedVector3Array] = []
	var tone := Color(wears / 8.0, 0, 0, 1)
	var first := true
	for r in rows:
		if r.x < hem - 0.03:
			continue
		var y := maxf(r.x, hem)
		if first and wears == Outfit.SUIT:
			rings.append(_wide(0.80, Vector4(0.80, 0.186, 0.126, 0.142), stout, loose + 0.004))
			rings.append(_wide(0.86, Vector4(0.86, 0.182, 0.122, 0.139), stout, loose))
		if first:
			# Turned in, so that nobody looks up into it.
			rings.push_front(_ring(rings[0][0].y if not rings.is_empty() else y, r.y * 0.86, r.z * 0.85, r.w * 0.85))
			first = false
		rings.append(_wide(y, r, stout, loose * (1.0 - _ease(1.35, 1.48, y))))
	_skin(rings, TORSO, Looks.COAT, tone)
	rings = []
	for r in _rows(_PELVIS):
		var wider := 1.04 if _woman else 1.0
		rings.append(_wide(r.x, Vector4(r.x, r.y * wider, r.z, r.w * wider), stout * 0.8, 0.0))
	if not _hidden:
		_skin(rings, TORSO, Looks.LEGS)
	if wears in [Outfit.JACKET, Outfit.SHIRT, Outfit.SUIT, Outfit.UNIFORM]: # a collar
		var thin := 0.92 if _woman else 1.0
		_skin([_ring(1.474, 0.112 * thin, 0.064, 0.078), _ring(1.488, 0.094 * thin, 0.076 * thin, 0.083), _ring(1.508, 0.080 * thin, 0.074 * thin, 0.080), _ring(1.528, 0.071 * thin, 0.068, 0.075), _ring(1.522, 0.062 * thin, 0.058, 0.066), _ring(1.48, 0.06, 0.055, 0.06)], TORSO, Looks.COAT, Color(wears / 8.0, 1, 0, 1))
	elif wears == Outfit.HOODIE: # the hood lies on the shoulders
		_skin([_ring(1.415, 0.05, 0.03, 0.045, Vector2(0, 0.10)), _ring(1.44, 0.10, 0.055, 0.075, Vector2(0, 0.075)), _ring(1.48, 0.112, 0.095, 0.092, Vector2(0, 0.045)), _ring(1.515, 0.096, 0.082, 0.085, Vector2(0, 0.035)), _ring(1.52, 0.075, 0.06, 0.06, Vector2(0, 0.02)), _ring(1.48, 0.06, 0.05, 0.05, Vector2(0, 0.01))], TORSO, Looks.COAT, Color(wears / 8.0, 1, 0, 1))
	if wears == Outfit.APRON and not _hidden: # the bib is painted on, and the rest hangs in front of the legs
		rings = []
		var many := 9 if _fine else 5
		for q: Vector3 in [Vector3(1.02, 0.168, 0.118), Vector3(0.96, 0.184, 0.124), Vector3(0.86, 0.194, 0.130), Vector3(0.70, 0.199, 0.139)]:
			var ring := PackedVector3Array()
			for face in 2:
				for m in many:
					var a := PI + PI * (m if face == 0 else many - 1 - m) / (many - 1.0)
					var bell := stout * exp(-pow((q.x - 1.06) / 0.16, 2.0))
					ring.append(Vector3(signf(cos(a)) * pow(absf(cos(a)), 0.8) * (q.y + bell * 0.04 - face * 0.006), q.x, -pow(absf(sin(a)), 0.6) * (q.z + bell * 0.09 - face * 0.006) - 0.012))
			rings.append(ring)
		_skin(rings, TORSO, Looks.COAT, Color(wears / 8.0, 0.25, 0, 1))
	if wears == Outfit.UNIFORM:
		var black := Color("15161a")
		_skin([_wide(0.965, Vector4(0, 0.170, 0.108, 0.125), stout, 0.004), _wide(0.968, Vector4(0, 0.176, 0.114, 0.131), stout, 0.004), _wide(1.008, Vector4(0, 0.172, 0.114, 0.124), stout, 0.004), _wide(1.012, Vector4(0, 0.166, 0.108, 0.118), stout, 0.004)], TORSO, Looks.OTHER, black)
		k.tag1 = Vector2(TORSO, 0)
		k.tag = Vector2(Looks.OTHER, 0)
		var side := 0.186 + stout * 0.03
		k.at_box(Vector3(side, 0.93, 0.0), Vector3(0.016, 0.065, 0.035), black)
		k.at_box(Vector3(side, 0.995, 0.012), Vector3(0.014, 0.022, 0.026), Color("2a2b2e"))
		k.at_box(Vector3(-side + 0.02, 0.965, -0.055), Vector3(0.016, 0.035, 0.028), black)
		k.at_box(Vector3(0, 0.988, -0.119 - stout * 0.05), Vector3(0.022, 0.016, 0.004), Color("b9a56a"))
		k.at_box(Vector3(-0.077, 1.345, -0.121), Vector3(0.017, 0.021, 0.006), Color("e0b64a"), Vector2(0.7, 1.0))
		k.at_box(Vector3(0.077, 1.355, -0.122), Vector3(0.026, 0.006, 0.004), Color("e0b64a"))
		k.at_box(Vector3(-0.125, 1.475, -0.045), Vector3(0.018, 0.028, 0.013), black) # the radio on the shoulder


## A ring of the trunk of somebody who may be stout, a little squarer than an ellipse.
func _wide(y: float, r: Vector4, stout: float, loose: float) -> PackedVector3Array:
	var bell := stout * exp(-pow((y - 1.06) / 0.16, 2.0))
	return _ring(y, r.y + loose + bell * 0.045, r.z + loose + bell * 0.085, r.w + loose + bell * 0.022, Vector2.ZERO, _round, lerpf(0.84, 0.66, _ease(1.3, 1.44, y)))


func _legs(wears: int, shoe: Color) -> void:
	var rows := _rows(_LEG)
	for s: float in [-1.0, 1.0]:
		var limb := LEG_L if s < 0.0 else LEG_R
		var rings: Array[PackedVector3Array] = []
		var lower := PackedFloat32Array()
		var foot := PackedFloat32Array()
		var bare: Array[PackedVector3Array] = []
		var bare_lower := PackedFloat32Array()
		var bare_foot := PackedFloat32Array()
		for r in rows:
			var x := s * lerpf(HIP.x + (0.006 if _woman else 0.0), 0.09, _ease(0.9, 0.5, r.x))
			var slim := 0.95 if _woman else 1.0
			var bend := 1.0 - _ease(0.42, 0.56, r.x)
			var last := 1.0 - _ease(0.07, 0.16, r.x)
			if _hidden and r.x < 0.4:
				break
			if wears == Outfit.TROUSERS or r.x > 0.5:
				var wide := 1.0 + (0.10 * _ease(0.75, 0.52, r.x) if wears == Outfit.SHORTS else 0.0)
				rings.append(_ring(r.x, r.y * slim * wide, r.z * slim * wide, r.w * slim * wide, Vector2(x, 0.0), _limb))
				lower.append(bend)
				foot.append(last)
			if wears == Outfit.SHORTS and r.x < 0.7:
				var thin := (0.86 if r.x > 0.15 else 0.76) * slim
				bare.append(_ring(r.x, r.y * thin, r.z * thin, r.w * thin, Vector2(x, 0.0), _limb))
				bare_lower.append(bend)
				bare_foot.append(last)
		if wears == Outfit.SHORTS:
			var end := rings[-1]
			rings.append(_ring(end[0].y + 0.004, 0.05, 0.055, 0.052, Vector2(s * 0.091, 0.0), _limb))
			lower.append(lower[-1])
			foot.append(0.0)
			_skin(bare, limb, Looks.SKIN, Color(1, 1, 1, 1), bare_lower, bare_foot)
			# Socks.
			_skin([_ring(0.17, 0.034, 0.037, 0.045, Vector2(s * 0.09, 0), _limb), _ring(0.165, 0.042, 0.044, 0.053, Vector2(s * 0.09, 0), _limb), _ring(0.10, 0.038, 0.045, 0.050, Vector2(s * 0.09, 0), _limb), _ring(0.07, 0.036, 0.046, 0.05, Vector2(s * 0.09, 0), _limb)], limb, Looks.OTHER, Color("d8d8d4"), PackedFloat32Array([1, 1, 1, 1]), PackedFloat32Array([0.0, 0.0, 0.7, 1.0]))
		_skin(rings, limb, Looks.LEGS, Color.WHITE, lower, foot)
		if _hidden:
			continue
		# The shoe goes from the heel to the toes.
		rings = []
		var small := 0.92 if _woman else 1.0
		for i in _SHOE.size():
			if not _fine and i % 2 == 1:
				continue
			var q := _SHOE[i]
			var ring := PackedVector3Array()
			for m in _limb:
				var a := TAU * m / _limb
				var c := signf(cos(a)) * pow(absf(cos(a)), 0.7)
				var up := signf(sin(a)) * pow(absf(sin(a)), 0.7)
				ring.append(Vector3(s * 0.09 + c * q.y * small, q.z * 0.5 * (1.0 + up), q.x * small))
			rings.append(ring)
		var all := PackedFloat32Array()
		all.resize(rings.size())
		all.fill(1.0)
		_skin(rings, limb, Looks.SHOE, shoe, all, all)


func _arms(wears: int) -> void:
	var narrow := 0.020 if _woman else 0.0
	var slim := 0.88 if _woman else 1.0
	for s: float in [-1.0, 1.0]:
		var limb := ARM_L if s < 0.0 else ARM_R
		var x := s * (SHOULDER.x - narrow)
		var short := wears in [Outfit.TEE, Outfit.VEST, Outfit.APRON]
		var ends := 1.32 if wears != Outfit.VEST else 1.38 # how far down the sleeve goes
		var loose: float = {Outfit.TEE: 0.002, Outfit.VEST: 0.0, Outfit.JACKET: 0.006, Outfit.SHIRT: 0.0, Outfit.HOODIE: 0.007, Outfit.SUIT: 0.004, Outfit.UNIFORM: 0.0, Outfit.APRON: 0.002}[wears]
		# Narrow shoulders, but the hands are where everybody has them: so they fit what is held.
		var place := func(y: float) -> Vector2: return Vector2(x + s * narrow * (1.0 - _ease(1.12, 1.40, y)), 0.0)
		var rings: Array[PackedVector3Array] = []
		var lower := PackedFloat32Array()
		for r in _rows(_SLEEVE):
			if short and r.x < ends:
				break
			var more := loose * (1.0 - _ease(1.42, 1.475, r.x))
			# The top leans in towards the neck, as shoulders do.
			var up := maxf(r.x - 1.40, 0.0)
			rings.append(_ring(r.x - up * 0.08, r.y * slim + more, r.z * slim + more, r.w * slim + more, place.call(r.x) - Vector2(s * up * 0.62, 0.0), _limb))
			lower.append(1.0 - _ease(1.095, 1.215, r.x))
		if short:
			var arm: Array[PackedVector3Array] = []
			var bend := PackedFloat32Array()
			if wears != Outfit.VEST:
				rings.append(_ring(1.265, 0.056 * slim, 0.059 * slim, 0.060 * slim, place.call(1.265), _limb))
				rings.append(_ring(1.262, 0.040 * slim, 0.042 * slim, 0.043 * slim, place.call(1.262), _limb))
				lower.append(0.0)
				lower.append(0.0)
			else: # the shoulder is bare as well
				arm = rings
				bend = lower
			for r in _rows(_BARE):
				if wears == Outfit.VEST and r.x > 1.30:
					continue
				arm.append(_ring(r.x, r.y * slim, r.z * slim, r.w * slim, place.call(r.x), _limb))
				bend.append(1.0 - _ease(1.095, 1.215, r.x))
			_skin(arm, limb, Looks.SKIN, Color.WHITE, bend)
		if wears != Outfit.VEST:
			_skin(rings, limb, Looks.COAT, Color(wears / 8.0, 0.5, 0, 1), lower)
		_hand(limb, s, s * SHOULDER.x, 0.9 if _woman else 1.0)


## A hand hangs with the thumb in front and the palm to the thigh. How much a corner
## curls when the fist closes is its last number.
func _hand(limb: int, s: float, x: float, small: float) -> void:
	var one := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1])
	var rings: Array[PackedVector3Array] = []
	for r in _rows(_PALM):
		rings.append(_ring(r.x, r.y * small, r.z * small, r.w * small, Vector2(x, 0), 8 if _fine else 6, 0.8))
	_skin(rings, limb, Looks.SKIN, Color.WHITE, one)
	if _fine:
		for f in 4:
			var z: float = [-0.031, -0.0105, 0.0105, 0.030][f] * small
			var long: float = [0.072, 0.080, 0.075, 0.058][f] * small
			var thick := 0.0092 * small
			_skin([_ring(0.805, 0.010, 0.0098, 0.0098, Vector2(x, z), 5), _ring(KNUCKLES - 0.012, thick, 0.0098, 0.0098, Vector2(x, z), 5), _ring(KNUCKLES - long * 0.5, thick, thick, thick, Vector2(x, z), 5), _ring(KNUCKLES - long * 0.92, thick * 0.85, thick * 0.85, thick * 0.85, Vector2(x, z), 5), _ring(KNUCKLES - long, 0.003, 0.003, 0.003, Vector2(x, z), 5)], limb, Looks.SKIN, Color(1, 1, 1, 0.95), one, PackedFloat32Array([0.0, 0.25, 0.6, 1.0, 1.0]))
		_skin([_ring(0.885, 0.012, 0.012, 0.012, Vector2(x - s * 0.002, -0.022), 6), _ring(0.86, 0.013, 0.014, 0.014, Vector2(x - s * 0.007, -0.038), 6), _ring(0.83, 0.011, 0.012, 0.012, Vector2(x - s * 0.013, -0.054), 6), _ring(0.805, 0.010, 0.010, 0.010, Vector2(x - s * 0.016, -0.060), 6), _ring(0.795, 0.003, 0.003, 0.003, Vector2(x - s * 0.017, -0.060), 6)], limb, Looks.SKIN, Color.WHITE, one)
	else:
		_skin([_ring(0.80, 0.013, 0.040, 0.036, Vector2(x, 0), 6, 0.8), _ring(0.76, 0.012, 0.038, 0.034, Vector2(x, 0), 6, 0.8), _ring(0.725, 0.006, 0.030, 0.026, Vector2(x, 0), 6, 0.8)], limb, Looks.SKIN, Color.WHITE, one, PackedFloat32Array([0.1, 0.6, 1.0]))


# ------------------------------------------------------------ the head

## A place on the skull: at a height, that many radians round from the right ear by way
## of the back.
func _skull(y: float, a: float, thick := 0.0) -> Vector3:
	var r := _HEAD[0]
	for i in _HEAD.size() - 1:
		if y <= _HEAD[i + 1].x or i == _HEAD.size() - 2:
			r = _HEAD[i].lerp(_HEAD[i + 1], clampf((y - _HEAD[i].x) / (_HEAD[i + 1].x - _HEAD[i].x), 0.0, 1.0))
			break
	var c := signf(cos(a)) * pow(absf(cos(a)), 0.92)
	var s := signf(sin(a)) * pow(absf(sin(a)), 0.92)
	var jaw := lerpf(0.94, 1.0, _ease(1.55, 1.66, y)) if _woman else 1.0
	var p := Vector3(c * (r.y * jaw + thick), y, _BACK + s * ((r.w if s > 0.0 else r.z) + thick))
	if thick == 0.0 and s < 0.0:
		# The eyes lie a little deeper than brow and cheeks.
		var off := Vector2((absf(p.x) - 0.031) / 0.017, (y - 1.662) / 0.012)
		p.z += 0.008 * exp(-off.length_squared())
	return p


func _head(o: Outfit) -> void:
	var hair := o.hair
	var beard := o.beard
	# How much of it turns with the head and not with the shoulders.
	var bend := func(rings: Array[PackedVector3Array]) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		for r in rings:
			out.append(_ease(1.47, 1.555, r[0].y))
		return out
	var thin := 0.88 if _woman else 1.0
	var neck: Array[PackedVector3Array] = []
	for r: Vector4 in [Vector4(1.45, 0.075, 0.060, 0.074), Vector4(1.485, 0.061, 0.055, 0.066), Vector4(1.52, 0.055, 0.051, 0.060), Vector4(1.55, 0.054, 0.050, 0.058), Vector4(1.585, 0.054, 0.046, 0.060)]:
		neck.append(_ring(r.x, r.y * thin, r.z * thin, r.w * thin, Vector2(0, 0.004), _limb))
	_skin(neck, HEAD, Looks.SKIN, Color(1, 0, 0, 0.9), bend.call(neck))
	var one := PackedFloat32Array()
	one.resize(24)
	one.fill(1.0)
	var rings: Array[PackedVector3Array] = []
	var sides := 20 if _fine else 8
	for i in _HEAD.size():
		if not _fine and i in [0, 2, 4, 6, 9, 11]:
			continue
		var ring := PackedVector3Array()
		for m in sides:
			ring.append(_skull(_HEAD[i].x, TAU * m / sides))
		rings.append(ring)
	_skin(rings, HEAD, Looks.SKIN, Color(1, 1.0 if beard else 0.0, 1, 1), one)
	var small := 0.85 if _woman else 1.0
	if _fine:
		_skin([_ring(1.672, 0.004, 0.004, 0.02, Vector2(0, -0.083), 8), _ring(1.655, 0.007 * small, 0.012, 0.02, Vector2(0, -0.085), 8), _ring(1.636, 0.010 * small, 0.021 * small, 0.02, Vector2(0, -0.086), 8), _ring(1.624, 0.0145 * small, 0.027 * small, 0.02, Vector2(0, -0.087), 8), _ring(1.614, 0.0145 * small, 0.022 * small, 0.02, Vector2(0, -0.087), 8), _ring(1.609, 0.007, 0.009, 0.02, Vector2(0, -0.087), 8)], HEAD, Looks.SKIN, Color(1, 0, 0, 1), one)
		if hair not in [Outfit.LONG, Outfit.CURLS, Outfit.AFRO, Outfit.BOB]:
			for s: float in [-1.0, 1.0]:
				_skin([_ring(1.675, 0.002, 0.006, 0.006, Vector2(s * 0.074, 0.016), 6), _ring(1.668, 0.008, 0.014, 0.016, Vector2(s * 0.078, 0.016), 6), _ring(1.648, 0.008, 0.014, 0.016, Vector2(s * 0.076, 0.013), 6), _ring(1.624, 0.006, 0.009, 0.010, Vector2(s * 0.071, 0.008), 6), _ring(1.616, 0.002, 0.003, 0.003, Vector2(s * 0.068, 0.006), 6)], HEAD, Looks.SKIN, Color(1, 0, 0, 0.92), one)
	else:
		_skin([_ring(1.66, 0.004, 0.006, 0.02, Vector2(0, -0.085), 4), _ring(1.622, 0.014 * small, 0.027 * small, 0.02, Vector2(0, -0.087), 4), _ring(1.607, 0.008, 0.008, 0.02, Vector2(0, -0.087), 4)], HEAD, Looks.SKIN, Color(1, 0, 0, 1), one)
	if o.hat != Outfit.NO_HAT: # hair lies flat under a hat
		if hair != Outfit.BALD:
			_crop(0.007, Vector3(1.735, 1.640, 1.575), 0.0)
		_hat(o)
	var bare := o.hat == Outfit.NO_HAT
	match hair:
		Outfit.SHORT:
			if bare:
				_crop(0.013, Vector3(1.733, 1.640, 1.572), 0.010)
		Outfit.SHAVED:
			if bare:
				_crop(0.0055, Vector3(1.738, 1.645, 1.580), 0.004)
		Outfit.CURLS:
			if bare:
				_crop(0.027, Vector3(1.728, 1.640, 1.565), 0.012, 0.22)
		Outfit.LONG:
			if bare:
				_crop(0.015, Vector3(1.728, 1.60, 1.56), 0.012)
			_skin([_ring(1.71, 0.070, 0.004, 0.085, Vector2(0, 0.022), sides), _ring(1.66, 0.088, 0.012, 0.096, Vector2(0, 0.022), sides), _ring(1.60, 0.090, 0.018, 0.094, Vector2(0, 0.022), sides), _ring(1.53, 0.088, 0.014, 0.090, Vector2(0, 0.028), sides), _ring(1.46, 0.084, 0.010, 0.072, Vector2(0, 0.045), sides), _ring(1.405, 0.066, 0.008, 0.050, Vector2(0, 0.066), sides), _ring(1.395, 0.03, 0.005, 0.02, Vector2(0, 0.075), sides)], HEAD, Looks.HAIR, Color(1, 1, 1, 1), PackedFloat32Array([1, 1, 1, 0.85, 0.6, 0.45, 0.45]))
		Outfit.TAIL:
			if bare:
				_crop(0.010, Vector3(1.735, 1.650, 1.585), 0.008)
			_skin([_ring(1.725, 0.010, 0.02, 0.012, Vector2(0, 0.112), 8), _ring(1.712, 0.020, 0.024, 0.022, Vector2(0, 0.128), 8), _ring(1.67, 0.026, 0.022, 0.024, Vector2(0, 0.143), 8), _ring(1.60, 0.029, 0.022, 0.022, Vector2(0, 0.145), 8), _ring(1.53, 0.024, 0.018, 0.018, Vector2(0, 0.137), 8), _ring(1.46, 0.013, 0.010, 0.010, Vector2(0, 0.127), 8), _ring(1.435, 0.002, 0.002, 0.002, Vector2(0, 0.123), 8)], HEAD, Looks.HAIR, Color.WHITE, PackedFloat32Array([1, 1, 1, 1, 0.9, 0.8, 0.8]))
		Outfit.BUN:
			if bare:
				_crop(0.010, Vector3(1.735, 1.650, 1.585), 0.008)
				_skin([_ring(1.708, 0.012, 0.012, 0.012, Vector2(0, 0.118), 8), _ring(1.718, 0.034, 0.030, 0.030, Vector2(0, 0.119), 8), _ring(1.742, 0.042, 0.038, 0.036, Vector2(0, 0.118), 8), _ring(1.766, 0.033, 0.030, 0.028, Vector2(0, 0.112), 8), _ring(1.776, 0.008, 0.008, 0.008, Vector2(0, 0.110), 8)], HEAD, Looks.HAIR, Color.WHITE, one)
		Outfit.AFRO:
			if bare:
				_crop(0.062, Vector3(1.730, 1.628, 1.545), 0.030, 0.10)
		Outfit.MOHAWK:
			if bare:
				_crop(0.0055, Vector3(1.738, 1.645, 1.580), 0.004)
				_crest()
		Outfit.BOB:
			if bare:
				_crop(0.016, Vector3(1.728, 1.60, 1.56), 0.012)
			_skin([_ring(1.71, 0.070, 0.004, 0.085, Vector2(0, 0.022), sides), _ring(1.66, 0.090, 0.014, 0.098, Vector2(0, 0.022), sides), _ring(1.60, 0.096, 0.030, 0.098, Vector2(0, 0.020), sides), _ring(1.555, 0.094, 0.034, 0.088, Vector2(0, 0.018), sides), _ring(1.548, 0.05, 0.010, 0.05, Vector2(0, 0.02), sides)], HEAD, Looks.HAIR, Color.WHITE, one)


## Hair, from a line that is given in front, over the ears and at the back up to the
## crown, and how much higher it stands on top.
func _crop(thick: float, line: Vector3, crest: float, rough := 0.0) -> void:
	var sides := 20 if _fine else 8
	var steps := 6 if _fine else 3
	var rings: Array[PackedVector3Array] = []
	for j in steps + 2:
		var t := maxf(j - 1.0, 0.0) / steps
		var ring := PackedVector3Array()
		for m in sides:
			var a := TAU * m / sides
			var s := sin(a)
			var low := lerpf(line.y, line.z, smoothstep(0.1, 0.8, s)) if s > 0.0 else lerpf(line.y, line.x, smoothstep(0.12, 0.62, -s))
			var y := lerpf(low, 1.785, 1.0 - pow(1.0 - t, 1.5))
			var fat := 0.0 if j == 0 else thick * (0.55 + 0.45 * smoothstep(0.0, 0.35, t))
			if rough > 0.0 and j > 0:
				fat *= 1.0 + rough * sin(a * 5.0 + t * 11.0) * cos(t * 7.0 + a * 2.0) * (1.0 - _ease(0.6, 0.9, t))
			if rough > 0.0 and j > 0: # curls stand off in tufts
				fat *= 1.0 + rough * 0.6 * float((m + j) % 2) * (1.0 - _ease(0.6, 0.9, t))
			var p := _skull(minf(y, 1.7845), a, fat * (1.0 - _ease(0.75, 1.0, t) * 0.85))
			p.y += (crest + fat * 0.9) * _ease(0.35, 1.0, t)
			ring.append(p)
		rings.append(ring)
	var one := PackedFloat32Array()
	one.resize(rings.size())
	one.fill(1.0)
	_skin(rings, HEAD, Looks.HAIR, Color.WHITE, one)


## What is left of a mohawk: a comb from the brow over the crown to the neck.
func _crest() -> void:
	var rings: Array[PackedVector3Array] = []
	var many := 14 if _fine else 7
	for j in many + 1:
		var t := float(j) / many
		var a := lerpf(-0.62, PI * 0.5 + 0.85, t) # round the skull, seen from its side; 0 is straight up
		var from := Vector3(0, 1.69 + cos(a) * 0.094, _BACK + sin(a) * 0.097)
		var out := Vector3(0, cos(a), sin(a))
		var high := (0.052 if j % 2 == 0 else 0.066) * sin(PI * clampf(t * 0.86 + 0.1, 0.0, 1.0)) + 0.004
		var w := 0.013 if j > 0 and j < many else 0.004
		rings.append(PackedVector3Array([from + Vector3(-w, 0, 0) - out * 0.008, from + Vector3(-w * 0.55, 0, 0) + out * high * 0.75, from + out * high, from + Vector3(w * 0.55, 0, 0) + out * high * 0.75, from + Vector3(w, 0, 0) - out * 0.008]))
	var one := PackedFloat32Array()
	one.resize(rings.size())
	one.fill(1.0)
	_skin(rings, HEAD, Looks.HAIR, Color.WHITE, one)


func _hat(o: Outfit) -> void:
	var sides := 20 if _fine else 8
	var ring := func(y: float, thick: float, flat := 0.0) -> PackedVector3Array:
		var out := PackedVector3Array()
		for m in sides:
			var p := _skull(minf(y, 1.7845), TAU * m / sides, thick)
			p.y = y + flat
			out.append(p)
		return out
	var one := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1, 1])
	var cloth: Color = Outfit.HAT_CLOTH[o.hat_tint][1]
	match o.hat:
		Outfit.CAP:
			_skin([ring.call(1.705, 0.004), ring.call(1.706, 0.013), ring.call(1.74, 0.014), ring.call(1.765, 0.013, 0.004), ring.call(1.779, 0.010, 0.010), ring.call(1.7845, 0.002, 0.013)], HEAD, Looks.HAT, cloth, one)
			_brim(1.712, 0.072, 0.082, cloth, Looks.HAT)
		Outfit.BEANIE:
			_skin([ring.call(1.690, 0.004), ring.call(1.689, 0.014), ring.call(1.722, 0.016), ring.call(1.724, 0.011), ring.call(1.757, 0.013, 0.004), ring.call(1.776, 0.011, 0.014), ring.call(1.7845, 0.002, 0.026)], HEAD, Looks.HAT, cloth, one)
		Outfit.PEAKED:
			var navy := Color("141d31")
			var top := func(y: float, x: float, front: float, back: float) -> PackedVector3Array: return _ring(y, x, front, back, Vector2(0, _BACK), sides)
			_skin([ring.call(1.700, 0.003), ring.call(1.700, 0.009), ring.call(1.738, 0.011), top.call(1.765, 0.108, 0.128, 0.122), top.call(1.782, 0.118, 0.142, 0.128), top.call(1.797, 0.108, 0.130, 0.118), top.call(1.802, 0.03, 0.04, 0.04), top.call(1.802, 0.001, 0.001, 0.001)], HEAD, Looks.OTHER, navy, one)
			_brim(1.708, 0.066, 0.068, Color("0b0b0d"), Looks.OTHER)
			k.tag1 = Vector2(HEAD, 1)
			k.tag = Vector2(Looks.OTHER, 0)
			k.at_box(Vector3(0, 1.752, -0.119), Vector3(0.016, 0.019, 0.006), Color("e0b64a"), Vector2(0.7, 1.0))


## The shade of a cap: a thin plate that hangs a little at its sides.
func _brim(y: float, wide: float, long: float, col: Color, stuff: int) -> void:
	var rings: Array[PackedVector3Array] = []
	for j in 5:
		var t := j / 4.0
		var ring := PackedVector3Array()
		var w := wide * sqrt(maxf(1.0 - t * t * 0.86, 0.0))
		for m in 8:
			var a := TAU * m / 8.0
			var x := cos(a) * w
			ring.append(Vector3(x, y - t * 0.012 - x * x * 2.4 + sin(a) * 0.004, -0.072 - t * long))
		rings.append(ring)
	_skin(rings, HEAD, stuff, col, PackedFloat32Array([1, 1, 1, 1, 1]))
