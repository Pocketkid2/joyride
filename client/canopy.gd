class_name Canopy
extends MeshInstance3D
## A parachute over somebody: nine cells of cloth that the air fills from the front, and the
## lines that lead from them down to two straps on the shoulders. It comes out as a bundle and
## fills from its middle. When they are down it falls over behind them, lies there for a while
## and is gone.

const HIGH := 5.4 ## metres from the shoulders to the cloth
const HALF := 0.76 ## radians that it reaches to each side, seen from there
const CELLS := 9
const LONG := 2.9 ## from its front to its back
const SHOULDERS := 1.44 ## how high those are on somebody who stands
## Along a cell from the front to the back: how far, and how thick it is there.
const _CUT: Array[Vector2] = [Vector2(0.0, 0.10), Vector2(0.09, 0.27), Vector2(0.27, 0.38), Vector2(0.48, 0.34), Vector2(0.74, 0.19), Vector2(1.0, 0.01)]
const COLOURS: Array[Array] = [["c8342a", "f2efe6"], ["1f5f9e", "f0b92c"], ["e2912a", "2b2f36"], ["2f7d57", "f2efe6"], ["f0c42e", "b8322c"], ["5b3f8c", "e8e4da"], ["2b2f36", "d9622b"], ["2a8f9c", "f2efe6"]]

const FALLS := 1.8 ## seconds until it lies on the ground
const LIES := 9.0 ## and until it is gone

static var _made := {}

var plan: Island = null
var _over := -1.0 ## seconds since nobody hung under it any more, below 0 if somebody does
var _from := Transform3D.IDENTITY
var _ground := Transform3D.IDENTITY


static func forget() -> void:
	_made.clear()


static func in_colour(which: int) -> ArrayMesh:
	which = posmod(which, COLOURS.size())
	if not _made.has(which):
		_made[which] = _sew(Color(COLOURS[which][0]), Color(COLOURS[which][1]))
	return _made[which]


static func over(look: int) -> Canopy:
	var c := Canopy.new()
	c.mesh = in_colour(hash(look) >> 5)
	return c


## Everything as seen from the shoulders, the front towards -Z.
static func _sew(main: Color, other: Color) -> ArrayMesh:
	var k := MeshKit.new()
	var ribs := CELLS * 2 + 1
	var top: Array[PackedVector3Array] = []
	var low: Array[PackedVector3Array] = []
	for j in ribs:
		var a := lerpf(-HALF, HALF, float(j) / (ribs - 1))
		var long := LONG * (1.0 - 0.28 * pow(absf(a) / HALF, 3.0))
		var full := 0.09 if j % 2 == 1 else 0.0 # between two ribs it bulges
		var up := PackedVector3Array()
		var under := PackedVector3Array()
		for q in _CUT:
			var z := (q.x - 0.40) * long
			var soft := full * minf(q.y * 4.0, 1.0)
			up.append(Vector3(sin(a) * (HIGH + q.y + soft), cos(a) * (HIGH + q.y + soft), z))
			under.append(Vector3(sin(a) * (HIGH - soft * 0.6), cos(a) * (HIGH - soft * 0.6), z))
		top.append(up)
		low.append(under)
	for j in ribs - 1:
		var cell := j / 2
		var col := other if cell in [0, 4, CELLS - 1] else main
		for n in _CUT.size() - 1:
			# UV.x: whether it is cloth, UV.y: how far back.
			var t0 := Vector2(1, _CUT[n].x)
			var t1 := Vector2(1, _CUT[n + 1].x)
			var band := col if n < 4 else col.darkened(0.12)
			k.quad(top[j][n], top[j][n + 1], top[j + 1][n + 1], top[j + 1][n], band, t0, t1, t1, t0)
			k.quad(low[j][n], low[j + 1][n], low[j + 1][n + 1], low[j][n + 1], band.darkened(0.18), t0, t0, t1, t1)
		k.quad(low[j][0], top[j][0], top[j + 1][0], low[j + 1][0], Color("191b1f"), Vector2(1, 0), Vector2(1, 0), Vector2(1, 0), Vector2(1, 0))
	for s: int in [0, ribs - 1]: # its ends, and the cloth that hangs from them
		var a := -HALF if s == 0 else HALF
		var down := Vector3(sin(a), cos(a), 0) * -0.55
		k.tag1 = Vector2(1, 0.3)
		for n in _CUT.size() - 1:
			k.quad(top[s][n], low[s][n], low[s][n + 1], top[s][n + 1], main.darkened(0.1))
		k.quad(low[s][1], low[s][1] + down * 0.7, low[s][3] + down, low[s][3], main)
		k.tri(low[s][3], low[s][3] + down, low[s][5], main)
	k.tag1 = Vector2.ZERO
	var grey := Color("55585d")
	for j in range(0, ribs, 2):
		var side := -1.0 if j < CELLS else 1.0
		if j == CELLS: # there is no rib in the very middle
			continue
		for n: int in [1, 3, 4]:
			var to := Vector3(side * 0.17, 0.42, (n - 2.5) * 0.045)
			_line(k, low[j][n], to, 0.0045, grey)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.05, 0.05]:
			_line(k, Vector3(side * 0.17, 0.42, z), Vector3(side * 0.145, -0.02, 0.02), 0.02, Color("22242a"))
	var m := MeshKit.to_mesh(k.arrays(), Looks.material("parachute"))
	m.custom_aabb = AABB(Vector3(-4.6, -1.0, -2.2), Vector3(9.2, 7.4, 4.4))
	return m


static func _line(k: MeshKit, a: Vector3, b: Vector3, thick: float, col: Color) -> void:
	var along := (b - a).normalized()
	var x := along.cross(Vector3.BACK).normalized() * thick
	var z := along.cross(x).normalized() * thick
	k.quad(a - x, b - x, b + x, a + x, col)
	k.quad(a - z, b - z, b + z, a + z, col)


## Over shoulders at `at`. `leans` is how far it banks to the left, `full` how much of it the
## air has filled.
func follow(at: Vector3, yaw: float, leans: float, nose: float, full: float) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, leans) * Basis(Vector3.RIGHT, nose)
	var wide := lerpf(0.09, 1.0, smoothstep(0.2, 1.0, full))
	var tall := lerpf(0.3, 1.0, smoothstep(0.0, 0.45, full)) * (1.0 + 0.06 * sin(minf(full, 1.0) * PI))
	var deep := lerpf(0.12, 1.0, smoothstep(0.1, 0.85, full))
	transform = Transform3D(b.scaled_local(Vector3(wide, tall, deep)), at)
	set_instance_shader_parameter("flaps", lerpf(3.5, 1.0, full))


## Nobody hangs under it any more.
func let_go(on: Island) -> void:
	plan = on
	_over = 0.0
	_from = transform


func _process(delta: float) -> void:
	if _over < 0.0:
		return
	if plan == null:
		queue_free()
		return
	if _over == 0.0: # whoever was under it is gone, and not down yet
		var floor_y := maxf(plan.ground(_from.origin.x, _from.origin.z, _from.origin.y + 0.5).x, Island.WATER_Y)
		if _from.origin.y - floor_y > SHOULDERS + 1.0:
			_from.origin += (Vector3(0, -4.0, 0) + _from.basis.orthonormalized() * Vector3(0, 0, -3.0)) * delta
			transform = _from
			return
		_ground = _lie_at(floor_y)
	_over += delta
	if _over > LIES:
		queue_free()
		return
	# It goes over backwards, and then the air leaves it.
	var t := minf(_over / FALLS, 1.0)
	var tips := Transform3D(_from.basis * Basis(Vector3.RIGHT, 1.45 * smoothstep(0.0, 1.0, t)), _from.origin.lerp(Vector3(_from.origin.x, _ground.origin.y + 0.05, _from.origin.z), smoothstep(0.1, 0.8, t)))
	var flat := lerpf(1.0, 0.035, smoothstep(0.25, 1.0, t)) * (1.0 - smoothstep(LIES - 1.2, LIES, _over))
	var press := _ground * Transform3D(Basis.from_scale(Vector3(1, maxf(flat, 0.002), 1)), Vector3.ZERO) * _ground.affine_inverse()
	transform = Transform3D(Basis.IDENTITY, Vector3(0, 0.06, 0)) * press * tips
	set_instance_shader_parameter("flaps", lerpf(2.5, 0.0, t))


## The ground behind them, as it slopes.
func _lie_at(floor_y: float) -> Transform3D:
	var at := _from.origin
	var back := Vector3(_from.basis.z.x, 0, _from.basis.z.z).normalized()
	var side := Vector3(back.z, 0, -back.x)
	var high := func(p: Vector3) -> float: return clampf(maxf(plan.ground(p.x, p.z, at.y + 0.5).x, Island.WATER_Y), floor_y - 2.5, floor_y + 2.5)
	var a := back * 5.4 + Vector3(0, high.call(at + back * 5.4) - floor_y, 0)
	var b := side * 6.0 + Vector3(0, high.call(at + side * 3.0 + back * 4.0) - high.call(at - side * 3.0 + back * 4.0), 0)
	var up := a.cross(b).normalized()
	if up.y < 0.0:
		up = -up
	var z := (back - up * back.dot(up)).normalized()
	return Transform3D(Basis(up.cross(z), up, z), Vector3(at.x, floor_y, at.z))
