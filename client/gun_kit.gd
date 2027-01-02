class_name GunKit
extends RefCounted
## What the weapons look like, and where hands go on them.
##
## Each is built round the place where the right fist closes, pointing along -Z with its
## top along +Y. A bat and a knife go up from the fist along +Y. Some have parts that move:
## the magazine, or whatever goes in when it is loaded, and the slide, bolt or pump.

enum { BODY, MAG, SLIDE }

## How far the grip leans back, in radians: a pistol's a little, the neck of a wooden
## stock a lot.
const LEAN: Array[float] = [0.0, 0.24, 0.24, 0.98, 0.0, 0.0, 0.34, 0.26, 0.92, 0.0, 0.16, 0.24]
## Where the other hand holds on: under the barrel, or round the fist.
enum { NONE, UNDER, ROUND }
const HELP: Array[int] = [NONE, ROUND, UNDER, UNDER, NONE, NONE, ROUND, UNDER, UNDER, NONE, ROUND, UNDER]
const FRONT: Array[Vector3] = [Vector3.ZERO, Vector3(0, -0.012, -0.012), Vector3(0, 0.022, -0.250), Vector3(0, 0.010, -0.330), Vector3.ZERO, Vector3.ZERO, Vector3(0, -0.012, -0.012),
	Vector3(0, 0.032, -0.300), Vector3(0, 0.014, -0.300), Vector3.ZERO, Vector3(0, -0.005, -0.215), Vector3(0, 0.020, -0.330)]
const MUZZLE: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0.053, -0.165), Vector3(0, 0.052, -0.415), Vector3(0, 0.058, -0.630), Vector3.ZERO, Vector3.ZERO, Vector3(0, 0.060, -0.215),
	Vector3(0, 0.057, -0.575), Vector3(0, 0.058, -0.700), Vector3.ZERO, Vector3(0, 0.100, -0.740), Vector3(0, 0.055, -0.680)]
## Where empty cases fly out, for those that throw them out.
const PORT: Array[Vector3] = [Vector3.INF, Vector3(0.014, 0.058, -0.05), Vector3(0.018, 0.055, -0.07), Vector3(0.020, 0.048, -0.08), Vector3.INF, Vector3.INF, Vector3.INF,
	Vector3(0.018, 0.056, -0.06), Vector3(0.016, 0.058, -0.06), Vector3.INF, Vector3.INF, Vector3(0.028, 0.050, -0.10)]
## Where the hand takes hold of the magazine, or of whatever goes in.
const GRAB: Array[Vector3] = [Vector3.ZERO, Vector3(0, -0.090, 0.030), Vector3(0, -0.110, -0.130), Vector3(0, 0.0, -0.120), Vector3.ZERO, Vector3.ZERO, Vector3(-0.020, 0.030, -0.045),
	Vector3(0, -0.100, -0.125), Vector3(0, -0.055, -0.095), Vector3.ZERO, Vector3(0, 0.070, -0.560), Vector3(-0.030, -0.080, -0.130)]
## How far the slide, the bolt or the pump goes back.
const TRAVEL: Array[float] = [0.0, 0.036, 0.055, 0.105, 0.0, 0.0, 0.0, 0.060, 0.055, 0.0, 0.0, 0.060]

static var _arrays := {}
static var _icons := {}

const _IRON := Color("1f2225")
const _DULL := Color("33373b")
const _DARK := Color("121315")
const _STEEL := Color("6d7276")
const _WOOD := Color("6b4527")
const _BRASS := Color("b98f3e")
const _OLIVE := Color("4c5238")
const _PALE := Color("c19a63")
const _RED := Color("a23327")

var k := MeshKit.new()


static func forget() -> void:
	_arrays.clear()
	_icons.clear()


## One of them, the way it is said above.
static func arrays(weapon: int) -> Array:
	if not _arrays.has(weapon):
		var kit := GunKit.new()
		kit.k.tag = Vector2(Looks.OTHER, 0)
		kit._part(BODY)
		match weapon:
			WeaponDB.PISTOL: kit._pistol()
			WeaponDB.SMG: kit._smg()
			WeaponDB.SHOTGUN: kit._shotgun()
			WeaponDB.BAT: kit._bat()
			WeaponDB.KNIFE: kit._knife()
			WeaponDB.REVOLVER: kit._revolver()
			WeaponDB.CARBINE: kit._carbine()
			WeaponDB.HUNTING: kit._hunting()
			WeaponDB.GRENADE: kit._grenade()
			WeaponDB.ROCKET: kit._rocket()
			WeaponDB.MACHINE_GUN: kit._machine_gun()
		_arrays[weapon] = kit.k.arrays()
	return _arrays[weapon]


## The same as the right hand has it in its fist, see BodyKit: ready to go in with the arm.
## In the left one it is the mirror image.
static func in_hand(weapon: int, left := false) -> Array:
	var a := arrays(weapon).duplicate()
	var hold := hold_right(weapon)
	var back := hold.affine_inverse()
	a[Mesh.ARRAY_VERTEX] = back * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var turn := Transform3D(back.basis, Vector3.ZERO)
	a[Mesh.ARRAY_NORMAL] = turn * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	if left:
		var over := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
		a[Mesh.ARRAY_VERTEX] = over * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		a[Mesh.ARRAY_NORMAL] = over * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX].duplicate()
		for k in range(0, idx.size(), 3):
			var i := idx[k]
			idx[k] = idx[k + 1]
			idx[k + 1] = i
		a[Mesh.ARRAY_INDEX] = idx
		var which: PackedVector2Array = a[Mesh.ARRAY_TEX_UV].duplicate()
		for k in which.size():
			which[k].x = BodyKit.GUN_L
		a[Mesh.ARRAY_TEX_UV] = which
	return a


## The rocket by itself, or a grenade, for when it flies: pointing along -Z, its middle at 0.
static func flying(weapon: int) -> Array:
	var kit := GunKit.new()
	if weapon == WeaponDB.GRENADE:
		kit._grenade()
	else:
		kit._warhead(Vector3(0, 0, -0.10))
	var a := kit.k.arrays()
	var still := PackedVector2Array() # to the shader for things that stand about it is one of them
	still.resize(a[Mesh.ARRAY_VERTEX].size())
	a[Mesh.ARRAY_TEX_UV] = still
	return a


## A picture for the weapon wheel, seen from its right side: flat, a metre long is 1.
static func icon(weapon: int) -> ArrayMesh:
	if not _icons.has(weapon):
		var a := arrays(weapon)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var up := weapon == WeaponDB.BAT or weapon == WeaponDB.KNIFE
		var order: Array = [] # from the far side to the near one, as nothing hides anything here
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			if n[idx[t]].x + n[idx[t + 1]].x + n[idx[t + 2]].x > 0.05:
				order.append([v[idx[t]].x + v[idx[t + 1]].x + v[idx[t + 2]].x, t])
		order.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		var out := PackedVector3Array()
		var cols := PackedColorArray()
		for o: Array in order:
			for m in 3:
				var i := idx[o[1] + m]
				var p := v[i]
				var flat := Vector2(-p.z, -p.y) if not up else Vector2(p.y, -p.z).rotated(-0.55)
				out.append(Vector3(flat.x, flat.y, 0))
				cols.append(c[i].lightened(0.30 + 0.20 * n[i].y))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = out
		arr[Mesh.ARRAY_COLOR] = cols
		var m := ArrayMesh.new()
		if not out.is_empty():
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_icons[weapon] = m
	return _icons[weapon]


# ------------------------------------------------------------ where the hands go

## A hand as BodyKit builds it hangs with its fingers along -Y, the thumb along -Z and the
## palm inwards. This is its middle once it is a fist, from the wrist.
static func _hollow(side: float) -> Vector3:
	return Vector3(-side * 0.038, -0.068, 0.0)


static func in_fist(side: float) -> Vector3:
	return _hollow(side)


## A hand by where its thumb points and, roughly, its fingers before they curl.
static func hand(thumb: Vector3, fingers: Vector3) -> Basis:
	var z := -thumb.normalized()
	var y := -(fingers - thumb * fingers.dot(thumb) / thumb.length_squared()).normalized()
	return Basis(y.cross(z), y, z)


## The wrist of a hand that closes round `at`.
static func wrist(b: Basis, at: Vector3, side: float) -> Transform3D:
	return Transform3D(b, at - b * _hollow(side))


## Where the right wrist is and how it is turned, from the weapon.
static func hold_right(weapon: int) -> Transform3D:
	var t := LEAN[weapon]
	if weapon == WeaponDB.BAT or weapon == WeaponDB.KNIFE:
		return wrist(hand(Vector3.UP, Vector3(0.0, 0.0, -1.0)), Vector3.ZERO, 1.0)
	if weapon == WeaponDB.GRENADE:
		return wrist(hand(Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3(0.004, 0.0, 0.0), 1.0)
	return wrist(hand(Vector3(0, cos(t), -sin(t)), Vector3(0, -sin(t), -cos(t))), Vector3(0, -0.012, 0.012), 1.0)


## And the left one, while nothing is being loaded.
static func hold_left(weapon: int) -> Transform3D:
	if weapon == WeaponDB.BAT:
		return wrist(hand(Vector3.UP, Vector3(0.35, 0.0, -1.0)), Vector3(0, -0.098, 0), -1.0)
	if HELP[weapon] == UNDER:
		return under(FRONT[weapon])
	return round_it(FRONT[weapon], LEAN[weapon])


static func under(at: Vector3) -> Transform3D:
	return wrist(hand(Vector3(-0.42, 0.10, -1.0), Vector3(1.0, 0.15, -0.42)), at + Vector3(0, 0.012, 0), -1.0)


## From the left, round something upright that leans back by `t`.
static func round_it(at: Vector3, t := 0.0) -> Transform3D:
	return wrist(hand(Vector3(0.10, cos(t), -sin(t)), Vector3(0.25, -sin(t), -cos(t))), at + Vector3(-0.012, 0.0, 0.0), -1.0)


# ------------------------------------------------------------ how they are made

func _part(n: int) -> void:
	k.tag1 = Vector2(BodyKit.GUN, n)


## A bar along the barrel from `z0` back to `z1`, with its edges taken off.
func _bar(z0: float, z1: float, x: float, y0: float, y1: float, col: Color, cut := 0.3, end := Vector2.ONE, mid_x := 0.0) -> void:
	var h := (y1 - y0) * 0.5
	var y := (y0 + y1) * 0.5
	var c := minf(x, h) * cut
	var out: Array[Vector2] = [Vector2(x, -h + c), Vector2(x, h - c), Vector2(x - c, h), Vector2(-x + c, h), Vector2(-x, h - c), Vector2(-x, -h + c), Vector2(-x + c, -h), Vector2(x - c, -h)]
	_loft(out, z0, z1, Vector2(mid_x, y), Vector2(mid_x, y), end, col)


## Something round along the barrel.
func _tube(z0: float, z1: float, r0: float, r1: float, y: float, col: Color, sides := 10, x := 0.0) -> void:
	var out: Array[Vector2] = []
	for m in sides:
		var a := TAU * (m + 0.5) / sides
		out.append(Vector2(cos(a), sin(a)) * r1)
	_loft(out, z0, z1, Vector2(x, y), Vector2(x, y), Vector2.ONE * (r0 / r1), col, true)


## An outline in x and y pulled along from `z1` at the back to `z0` in front, where it is
## `end` times as large and round another middle.
func _loft(out: Array[Vector2], z0: float, z1: float, mid0: Vector2, mid1: Vector2, end: Vector2, col: Color, smooth := false) -> void:
	var n := out.size()
	for m in n:
		var a := out[m]
		var b := out[(m + 1) % n]
		var p := Vector3(a.x + mid1.x, a.y + mid1.y, z1)
		var q := Vector3(b.x + mid1.x, b.y + mid1.y, z1)
		var r := Vector3(b.x * end.x + mid0.x, b.y * end.y + mid0.y, z0)
		var s := Vector3(a.x * end.x + mid0.x, a.y * end.y + mid0.y, z0)
		k.quad(p, s, r, q, col)
		if smooth:
			var f := k.n.size()
			for e in 4:
				var o: Vector2 = [a, a, b, b][e]
				k.n[f - 4 + e] = Vector3(o.x, o.y, 0).normalized()
	for m in range(1, n - 1):
		var f0 := Vector3(mid0.x, mid0.y, z0)
		var f1 := Vector3(mid1.x, mid1.y, z1)
		k.tri(f0 + Vector3(out[0].x * end.x, out[0].y * end.y, 0), f0 + Vector3(out[m + 1].x * end.x, out[m + 1].y * end.y, 0), f0 + Vector3(out[m].x * end.x, out[m].y * end.y, 0), col.darkened(0.25))
		k.tri(f1 + Vector3(out[0].x, out[0].y, 0), f1 + Vector3(out[m].x, out[m].y, 0), f1 + Vector3(out[m + 1].x, out[m + 1].y, 0), col.darkened(0.15))


## Something flat seen from the side, given as y and z round its edge, anticlockwise seen
## from the right with the muzzle to the right. Its edges are rounded off a little.
func _plate(edge: Array[Vector2], x: float, col: Color, thin := 0.72) -> void:
	var mid := Vector2.ZERO
	for q in edge:
		mid += q / edge.size()
	var n := edge.size()
	for side: float in [1.0, -1.0]:
		for m in n:
			var a := edge[m]
			var b := edge[(m + 1) % n]
			var ai := a.lerp(mid, 0.0) + (mid - a).normalized() * minf(x * 0.7, 0.012)
			var bi := b.lerp(mid, 0.0) + (mid - b).normalized() * minf(x * 0.7, 0.012)
			var p := [Vector3(0, a.x, a.y), Vector3(0, b.x, b.y), Vector3(side * x, bi.x, bi.y), Vector3(side * x, ai.x, ai.y)]
			p[0].x = side * x * thin * 0.6
			p[1].x = side * x * thin * 0.6
			if side > 0.0:
				k.quad(p[0], p[1], p[2], p[3], col)
				k.tri(p[3], p[2], Vector3(side * x, mid.x, mid.y), col)
			else:
				k.quad(p[1], p[0], p[3], p[2], col)
				k.tri(p[2], p[3], Vector3(side * x, mid.x, mid.y), col)
			if side > 0.0:
				var w := x * thin * 0.6
				k.quad(Vector3(-w, a.x, a.y), Vector3(-w, b.x, b.y), Vector3(w, b.x, b.y), Vector3(w, a.x, a.y), col.darkened(0.08))


## A grip that leans back, with its top where the frame begins.
func _grip(t: float, long: float, x: float, z: float, col: Color, at := Vector3(0, -0.026, 0.014)) -> void:
	k.box(Transform3D(Basis(Vector3.RIGHT, -t), at), Vector3(x, long * 0.5, z), col, Vector2(0.92, 0.88))
	k.box(Transform3D(Basis(Vector3.RIGHT, -t), at), Vector3(x * 0.72, long * 0.485, z * 1.14), col.darkened(0.12), Vector2(0.92, 0.88))


func _trigger(y: float, z: float) -> void:
	k.at_box(Vector3(0, y - 0.030, z - 0.012), Vector3(0.0035, 0.002, 0.026), _IRON)
	k.at_box(Vector3(0, y - 0.015, z - 0.037), Vector3(0.0035, 0.016, 0.002), _IRON)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0, y - 0.013, z - 0.012)), Vector3(0.0025, 0.010, 0.0025), _DARK)


func _pistol() -> void:
	_bar(-0.132, 0.026, 0.0115, 0.024, 0.041, _DULL)
	_grip(0.24, 0.100, 0.0150, 0.0235, _DULL)
	_trigger(0.026, -0.020)
	_tube(-0.163, -0.150, 0.0062, 0.0062, 0.053, _DARK, 8)
	_part(SLIDE)
	_bar(-0.156, 0.030, 0.0130, 0.039, 0.067, _IRON, 0.28)
	k.at_box(Vector3(0, 0.069, -0.146), Vector3(0.0018, 0.0032, 0.004), _DARK)
	k.at_box(Vector3(0.0045, 0.069, 0.018), Vector3(0.0025, 0.0032, 0.004), _DARK)
	k.at_box(Vector3(-0.0045, 0.069, 0.018), Vector3(0.0025, 0.0032, 0.004), _DARK)
	for m in 4: # to get hold of it
		k.at_box(Vector3(0, 0.053, 0.004 + m * 0.006), Vector3(0.0135, 0.010, 0.0012), _DARK)
	_part(MAG)
	k.box(Transform3D(Basis(Vector3.RIGHT, -0.24), Vector3(0, -0.036, 0.0165)), Vector3(0.0105, 0.045, 0.0165), _STEEL.darkened(0.3))
	k.box(Transform3D(Basis(Vector3.RIGHT, -0.24), Vector3(0, -0.080, 0.0275)), Vector3(0.0150, 0.0055, 0.0235), _DARK)
	_part(BODY)


func _revolver() -> void:
	_bar(-0.080, 0.012, 0.0100, 0.012, 0.028, _STEEL.darkened(0.35))
	_bar(-0.084, 0.012, 0.0100, 0.074, 0.083, _STEEL.darkened(0.35))
	_bar(-0.010, 0.014, 0.0100, 0.024, 0.078, _STEEL.darkened(0.35))
	_bar(-0.092, -0.076, 0.0100, 0.020, 0.080, _STEEL.darkened(0.35))
	_tube(-0.212, -0.080, 0.0098, 0.0105, 0.060, _STEEL.darkened(0.3), 10)
	_bar(-0.205, -0.088, 0.0065, 0.036, 0.052, _STEEL.darkened(0.35))
	_tube(-0.2125, -0.205, 0.0060, 0.0060, 0.060, _DARK, 8)
	k.at_box(Vector3(0, 0.075, -0.196), Vector3(0.0016, 0.006, 0.010), _DARK)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0, 0.080, 0.022)), Vector3(0.0035, 0.012, 0.004), _DARK)
	_plate([Vector2(0.034, -0.004), Vector2(0.040, 0.016), Vector2(0.000, 0.032), Vector2(-0.055, 0.050), Vector2(-0.075, 0.046), Vector2(-0.072, 0.010), Vector2(-0.030, -0.006)], 0.0150, _WOOD, 0.9)
	_trigger(0.018, -0.022)
	_part(MAG)
	_tube(-0.073, -0.013, 0.0205, 0.0205, 0.050, _STEEL.darkened(0.2), 12)
	for m in 6:
		var a := TAU * m / 6.0
		_tube(-0.0140, -0.0115, 0.0058, 0.0058, 0.050 + sin(a) * 0.0125, _BRASS, 6, cos(a) * 0.0125)
	_part(BODY)


func _smg() -> void:
	_bar(-0.185, 0.075, 0.0185, 0.026, 0.076, _IRON, 0.35)
	_bar(-0.330, -0.185, 0.0205, 0.020, 0.066, _DULL, 0.4)
	for m in 3:
		k.at_box(Vector3(0, 0.043, -0.215 - m * 0.040), Vector3(0.0212, 0.006, 0.014), _DARK)
	_tube(-0.400, -0.330, 0.0085, 0.0085, 0.052, _IRON, 8)
	_tube(-0.415, -0.395, 0.0110, 0.0110, 0.052, _DARK, 8)
	_tube(-0.345, -0.335, 0.0165, 0.0165, 0.070, _DARK, 10) # the front sight in its ring
	k.at_box(Vector3(0, 0.084, 0.045), Vector3(0.008, 0.010, 0.012), _DARK)
	_grip(0.24, 0.100, 0.0150, 0.0225, _DULL)
	_trigger(0.026, -0.022)
	_bar(-0.150, -0.105, 0.0150, -0.002, 0.030, _IRON) # the well
	k.at_box(Vector3(0.0125, 0.060, 0.165), Vector3(0.0045, 0.0055, 0.095), _DULL)
	k.at_box(Vector3(-0.0125, 0.060, 0.165), Vector3(0.0045, 0.0055, 0.095), _DULL)
	_plate([Vector2(0.078, 0.252), Vector2(0.078, 0.270), Vector2(-0.040, 0.276), Vector2(-0.052, 0.258), Vector2(0.030, 0.246)], 0.0160, _DARK)
	_part(SLIDE)
	k.at_box(Vector3(-0.024, 0.066, -0.200), Vector3(0.010, 0.005, 0.006), _STEEL.darkened(0.3))
	_part(MAG)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, -0.035, -0.130)), Vector3(0.0110, 0.060, 0.0175), _DARK)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.24), Vector3(0, -0.130, -0.148)), Vector3(0.0110, 0.045, 0.0170), _DARK)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.24), Vector3(0, -0.175, -0.159)), Vector3(0.0130, 0.005, 0.0195), _DULL)
	_part(BODY)


func _stock(col: Color, long: float, drop: float, x := 0.0185) -> void:
	_plate([Vector2(0.050, -0.005), Vector2(0.052, 0.020), Vector2(0.026, 0.085), Vector2(0.050 - drop, 0.130), Vector2(0.046 - drop, long - 0.012), Vector2(-0.078 - drop * 0.6, long - 0.004),
			Vector2(-0.070 - drop * 0.6, long * 0.62), Vector2(-0.030, 0.070), Vector2(-0.002, 0.020), Vector2(0.014, -0.010)], x, col, 0.85)
	_plate([Vector2(0.046 - drop, long - 0.012), Vector2(0.044 - drop, long + 0.004), Vector2(-0.080 - drop * 0.6, long + 0.012), Vector2(-0.078 - drop * 0.6, long - 0.004)], x * 1.02, _DARK, 0.85)


func _shotgun() -> void:
	_bar(-0.175, 0.020, 0.0190, 0.020, 0.070, _IRON, 0.35)
	_tube(-0.620, -0.170, 0.0105, 0.0115, 0.058, _IRON, 10)
	_tube(-0.622, -0.600, 0.0085, 0.0085, 0.058, _DARK, 8)
	_tube(-0.520, -0.170, 0.0115, 0.0115, 0.033, _DULL, 10)
	_tube(-0.530, -0.505, 0.0135, 0.0135, 0.033, _IRON, 10)
	k.at_box(Vector3(0, 0.071, -0.610), Vector3(0.002, 0.003, 0.003), _BRASS)
	k.at_box(Vector3(0.0192, 0.048, -0.080), Vector3(0.0010, 0.010, 0.032), _DARK)
	_stock(_WOOD, 0.310, 0.012)
	_trigger(0.022, -0.030)
	_part(SLIDE)
	_bar(-0.420, -0.250, 0.0235, 0.009, 0.050, _WOOD, 0.45)
	for m in 5:
		k.at_box(Vector3(0, 0.029, -0.275 - m * 0.030), Vector3(0.0242, 0.013, 0.004), _WOOD.darkened(0.35))
	_part(MAG) # a shell, seen only while one is loaded
	_tube(-0.150, -0.105, 0.0100, 0.0100, 0.008, _RED, 8)
	_tube(-0.105, -0.092, 0.0108, 0.0108, 0.008, _BRASS, 8)
	_part(BODY)


func _carbine() -> void:
	_bar(-0.165, 0.050, 0.0165, 0.036, 0.078, _IRON, 0.3)
	_bar(-0.150, 0.045, 0.0140, 0.012, 0.038, _DULL, 0.25)
	_bar(-0.168, -0.092, 0.0150, -0.004, 0.030, _DULL, 0.25)
	_tube(-0.420, -0.165, 0.0225, 0.0240, 0.057, _DULL, 8)
	for m in 4:
		_tube(-0.215 - m * 0.055, -0.203 - m * 0.055, 0.0250, 0.0250, 0.057, _IRON, 8)
	_tube(-0.545, -0.420, 0.0085, 0.0085, 0.057, _IRON, 8)
	_tube(-0.578, -0.540, 0.0115, 0.0115, 0.057, _DARK, 8)
	_bar(-0.410, 0.045, 0.0085, 0.077, 0.084, _DARK, 0.2) # the rail
	_plate([Vector2(0.080, -0.430), Vector2(0.080, -0.395), Vector2(0.104, -0.408), Vector2(0.104, -0.418)], 0.0040, _DARK)
	_bar(-0.080, -0.020, 0.0150, 0.084, 0.092, _DARK) # a sight with a red dot
	_tube(-0.078, -0.022, 0.0165, 0.0165, 0.107, _IRON, 10)
	_tube(-0.0795, -0.0775, 0.0130, 0.0130, 0.107, Color("5b3b52"), 10)
	_tube(-0.0225, -0.0205, 0.0130, 0.0130, 0.107, Color("2c3f4a"), 10)
	_grip(0.26, 0.100, 0.0145, 0.0215, _DULL)
	_trigger(0.016, -0.024)
	_tube(0.045, 0.165, 0.0135, 0.0135, 0.056, _IRON, 10)
	_plate([Vector2(0.078, 0.120), Vector2(0.080, 0.275), Vector2(-0.045, 0.285), Vector2(-0.050, 0.265), Vector2(0.018, 0.190), Vector2(0.034, 0.120)], 0.0175, _DULL)
	_part(SLIDE)
	k.at_box(Vector3(-0.020, 0.066, -0.020), Vector3(0.007, 0.005, 0.010), _STEEL.darkened(0.35))
	k.at_box(Vector3(0, 0.072, 0.052), Vector3(0.014, 0.004, 0.006), _DARK)
	_part(MAG)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, -0.022, -0.126)), Vector3(0.0110, 0.045, 0.0300), _DARK)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.24), Vector3(0, -0.100, -0.139)), Vector3(0.0110, 0.045, 0.0295), _DARK)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.30), Vector3(0, -0.146, -0.151)), Vector3(0.0130, 0.005, 0.0325), _DULL)
	_part(BODY)


func _hunting() -> void:
	_stock(_WOOD, 0.330, 0.010)
	_plate([Vector2(0.050, -0.005), Vector2(0.016, -0.005), Vector2(0.012, -0.150), Vector2(0.018, -0.400), Vector2(0.034, -0.425), Vector2(0.050, -0.420)], 0.0195, _WOOD, 0.9)
	_bar(-0.170, 0.030, 0.0145, 0.044, 0.072, _IRON, 0.4)
	_tube(-0.700, -0.165, 0.0082, 0.0110, 0.058, _IRON, 10)
	_tube(-0.7015, -0.690, 0.0060, 0.0060, 0.058, _DARK, 8)
	_tube(-0.235, 0.060, 0.0125, 0.0125, 0.104, _DARK, 12) # the scope
	_tube(-0.300, -0.235, 0.0205, 0.0135, 0.104, _DARK, 12)
	_tube(-0.3015, -0.2990, 0.0180, 0.0180, 0.104, Color("35505c"), 12)
	_tube(0.055, 0.095, 0.0175, 0.0135, 0.104, _DARK, 12)
	_tube(-0.105, -0.075, 0.0180, 0.0180, 0.104, _IRON, 10)
	for z: float in [-0.140, -0.015]:
		_bar(z - 0.010, z + 0.010, 0.0080, 0.070, 0.095, _IRON)
	_trigger(0.018, -0.028)
	_part(SLIDE)
	k.at_box(Vector3(0.022, 0.060, -0.020), Vector3(0.010, 0.004, 0.005), _STEEL)
	_part(MAG)
	_bar(-0.128, -0.062, 0.0110, -0.036, 0.018, _DARK, 0.2)
	_part(BODY)


func _machine_gun() -> void:
	_bar(-0.245, 0.110, 0.0255, 0.012, 0.072, _IRON, 0.3)
	_bar(-0.215, 0.055, 0.0275, 0.070, 0.090, _DULL, 0.35) # the lid over the belt
	_tube(-0.500, -0.245, 0.0205, 0.0220, 0.055, _DULL, 10)
	for m in 5:
		_tube(-0.275 - m * 0.048, -0.262 - m * 0.048, 0.0228, 0.0228, 0.055, _DARK, 10)
	_tube(-0.640, -0.500, 0.0125, 0.0125, 0.055, _IRON, 10)
	_tube(-0.685, -0.635, 0.0185, 0.0140, 0.055, _DARK, 10)
	k.at_box(Vector3(0, 0.092, -0.490), Vector3(0.0025, 0.018, 0.005), _DARK)
	for s: float in [-1.0, 1.0]: # the two legs, folded back
		k.box(Transform3D(Basis(Vector3.RIGHT, 0.10) * Basis(Vector3.UP, s * 0.04), Vector3(s * 0.014, 0.018, -0.400)), Vector3(0.0045, 0.0055, 0.120), _DULL)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(0.0, 0.118, -0.220)), Vector3(0.007, 0.007, 0.060), _DARK) # to carry it by
	k.at_box(Vector3(0, 0.100, -0.170), Vector3(0.0045, 0.018, 0.006), _DARK)
	k.at_box(Vector3(0, 0.100, -0.265), Vector3(0.0045, 0.022, 0.006), _DARK)
	_grip(0.24, 0.105, 0.0155, 0.0225, _DARK)
	_trigger(0.014, -0.024)
	_plate([Vector2(0.070, 0.105), Vector2(0.074, 0.330), Vector2(-0.045, 0.345), Vector2(-0.055, 0.320), Vector2(0.006, 0.180), Vector2(0.018, 0.105)], 0.0200, _DARK)
	_part(SLIDE)
	k.at_box(Vector3(0.034, 0.040, -0.040), Vector3(0.010, 0.005, 0.007), _STEEL.darkened(0.3))
	_part(MAG)
	_bar(-0.200, -0.065, 0.0400, -0.120, 0.012, _OLIVE, 0.2, Vector2.ONE, -0.016)
	k.at_box(Vector3(-0.016, -0.054, -0.133), Vector3(0.0410, 0.004, 0.069), _OLIVE.darkened(0.25))
	for m in 5: # the belt, up into the gun from the left
		_tube(-0.165, -0.105, 0.0055, 0.0055, 0.018 + m * 0.011, _BRASS, 6, -0.036 + m * 0.002)
	_part(BODY)


func _rocket() -> void:
	_tube(-0.450, 0.420, 0.0400, 0.0400, 0.100, _OLIVE, 14)
	_tube(0.415, 0.520, 0.0400, 0.0600, 0.100, _OLIVE.darkened(0.2), 14)
	_tube(0.5195, 0.5205, 0.0450, 0.0450, 0.100, _DARK, 12)
	_tube(-0.462, -0.440, 0.0440, 0.0440, 0.100, _OLIVE.darkened(0.25), 14)
	_tube(-0.050, 0.190, 0.0435, 0.0435, 0.100, _WOOD, 14) # so that the cheek stays cool
	_grip(0.16, 0.105, 0.0150, 0.0220, _DARK)
	_bar(-0.040, 0.040, 0.0110, 0.022, 0.064, _IRON)
	_trigger(0.024, -0.026)
	k.at_box(Vector3(0, -0.012, -0.215), Vector3(0.0140, 0.058, 0.0170), _DARK, Vector2(1.0, 1.1))
	k.at_box(Vector3(0, 0.054, -0.215), Vector3(0.0100, 0.012, 0.0240), _IRON)
	k.at_box(Vector3(-0.050, 0.150, -0.160), Vector3(0.010, 0.030, 0.045), _DARK) # the sight
	k.at_box(Vector3(-0.050, 0.108, -0.160), Vector3(0.006, 0.020, 0.010), _IRON)
	_part(MAG)
	_warhead(Vector3(0, 0.100, -0.450))
	_part(BODY)


## What sticks out in front of the launcher, and flies away.
func _warhead(at: Vector3) -> void:
	_tube(at.z - 0.080, at.z + 0.120, 0.0230, 0.0230, at.y, _DULL, 10)
	_tube(at.z - 0.150, at.z - 0.070, 0.0460, 0.0250, at.y, _OLIVE.darkened(0.15), 12)
	_tube(at.z - 0.185, at.z - 0.150, 0.0460, 0.0460, at.y, _BRASS.darkened(0.25), 12)
	_tube(at.z - 0.265, at.z - 0.185, 0.0140, 0.0460, at.y, _OLIVE.darkened(0.15), 12)
	_tube(at.z - 0.290, at.z - 0.265, 0.0060, 0.0110, at.y, _STEEL, 8)


func _upright(rings: Array[Vector2], col: Color, sides := 12) -> void:
	for j in rings.size() - 1:
		var from := k.n.size()
		var a := rings[j]
		var b := rings[j + 1]
		for m in sides:
			var p := Vector3(cos(TAU * m / sides), 0, -sin(TAU * m / sides))
			var q := Vector3(cos(TAU * (m + 1) / sides), 0, -sin(TAU * (m + 1) / sides))
			var up := Vector3(0, 1, 0)
			k.quad(p * maxf(a.y, 0.0005) + up * a.x, q * maxf(a.y, 0.0005) + up * a.x, q * maxf(b.y, 0.0005) + up * b.x, p * maxf(b.y, 0.0005) + up * b.x, col)
			var slope := Vector3(0, a.y - b.y, 0) / maxf(b.x - a.x, 0.0005)
			for e in 4:
				k.n[from + m * 4 + e] = ([p, q, q, p][e] + slope).normalized()


func _bat() -> void:
	_upright([Vector2(-0.165, 0.0), Vector2(-0.164, 0.021), Vector2(-0.152, 0.024), Vector2(-0.142, 0.014)], _PALE)
	_upright([Vector2(-0.142, 0.0145), Vector2(0.080, 0.0145)], _DARK)
	_upright([Vector2(0.080, 0.0135), Vector2(0.200, 0.0160), Vector2(0.330, 0.0230), Vector2(0.440, 0.0305), Vector2(0.560, 0.0335), Vector2(0.640, 0.0335), Vector2(0.664, 0.0290), Vector2(0.674, 0.0160), Vector2(0.676, 0.0)], _PALE)
	_upright([Vector2(0.470, 0.0325), Vector2(0.474, 0.0325)], _RED)


func _knife() -> void:
	k.at_box(Vector3(0, -0.004, 0), Vector3(0.0105, 0.058, 0.0155), _DARK, Vector2(0.9, 0.9))
	k.at_box(Vector3(0, -0.060, 0), Vector3(0.0110, 0.006, 0.0165), _STEEL.darkened(0.3))
	k.at_box(Vector3(0, 0.056, 0), Vector3(0.0080, 0.004, 0.0250), _STEEL.darkened(0.2))
	# The blade: its edge in front, thick at the back, with a point.
	var back := [Vector3(0, 0.060, 0.014), Vector3(0, 0.190, 0.014), Vector3(0, 0.236, 0.0)]
	var edge := [Vector3(0, 0.060, -0.016), Vector3(0, 0.180, -0.018), Vector3(0, 0.236, 0.0)]
	var steel := Color("b9bfc4")
	for s: float in [1.0, -1.0]:
		for j in 2:
			var b0: Vector3 = back[j] + Vector3(s * 0.0022, 0, 0) * (1.0 - j * 0.4)
			var b1: Vector3 = back[j + 1] + (Vector3(s * 0.0013, 0, 0) if j == 0 else Vector3.ZERO)
			if s > 0.0:
				k.quad(b0, edge[j], edge[j + 1], b1, steel)
			else:
				k.quad(edge[j], b0, b1, edge[j + 1], steel)
	k.quad(back[0] + Vector3(-0.0022, 0, 0), back[0] + Vector3(0.0022, 0, 0), back[1] + Vector3(0.0013, 0, 0), back[1] + Vector3(-0.0013, 0, 0), steel.darkened(0.2))


func _grenade() -> void:
	_upright([Vector2(-0.044, 0.0), Vector2(-0.043, 0.014), Vector2(-0.034, 0.025), Vector2(-0.018, 0.0305), Vector2(0.004, 0.0315), Vector2(0.022, 0.0275), Vector2(0.034, 0.018), Vector2(0.038, 0.012)], _OLIVE)
	_upright([Vector2(-0.006, 0.0320), Vector2(0.000, 0.0322)], Color("c4a834"))
	_upright([Vector2(0.036, 0.0110), Vector2(0.058, 0.0100), Vector2(0.060, 0.0)], _STEEL.darkened(0.2), 8)
	_plate([Vector2(0.060, -0.010), Vector2(0.063, 0.014), Vector2(0.050, 0.030), Vector2(-0.012, 0.037), Vector2(-0.012, 0.034), Vector2(0.040, 0.024), Vector2(0.055, 0.008)], 0.0055, _STEEL, 0.9)
