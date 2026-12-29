class_name Ragdoll
extends RefCounted
## A body that nobody holds up any more: fourteen points that fall, held together by how
## long bones are and how far joints go. It rolls over hoods, slides along the road and
## comes to rest against walls. Only seen, by everybody a little differently: where
## somebody died is for the server to say, and it says what hit them, and how hard.
##
## The points become what person.gdshader wants to know: where hips, hands and feet are,
## which way knees and elbows point, and how chest and head are turned.

enum { HIP_L, HIP_R, WAIST, SHOULDER_L, SHOULDER_R, HEAD, ELBOW_L, ELBOW_R, HAND_L, HAND_R, KNEE_L, KNEE_R, FOOT_L, FOOT_R }
const POINTS := 14
const DT := 1.0 / 60.0
const MOST: Array[int] = [4, 8, 12] ## at once, by how much detail one wants
const SETTLES := 1.0 ## seconds after which one can be left lying as it is, if somebody else needs its place
const TURNS := 5 ## how often the bones are put right in each step
const GRAVITY := 12.5
const RUBS := 0.62

## How somebody stands, and as how big a ball each point meets the ground.
const STANDS: Array[Vector3] = [Vector3(-0.092, 0.93, 0), Vector3(0.092, 0.93, 0), Vector3(0, 1.05, 0), Vector3(-0.185, 1.44, 0), Vector3(0.185, 1.44, 0), Vector3(0, 1.665, 0),
		Vector3(-0.215, 1.157, 0.02), Vector3(0.215, 1.157, 0.02), Vector3(-0.235, 0.899, -0.02), Vector3(0.235, 0.899, -0.02),
		Vector3(-0.098, 0.49, -0.01), Vector3(0.098, 0.49, -0.01), Vector3(-0.105, 0.09, 0), Vector3(0.105, 0.09, 0)]
const BIG: Array[float] = [0.105, 0.105, 0.11, 0.075, 0.075, 0.10, 0.045, 0.045, 0.04, 0.04, 0.06, 0.06, 0.055, 0.055]
## How easily each is moved by the others.
const LIGHT: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.3, 2.2, 2.2, 3.0, 3.0, 1.5, 1.5, 2.2, 2.2]

## Two points, and how near and how far apart they may be.
const TIES: Array[Array] = [
	[HIP_L, HIP_R, 0.184, 0.184], [SHOULDER_L, SHOULDER_R, 0.37, 0.37],
	[HIP_L, WAIST, 0.1512, 0.1512], [HIP_R, WAIST, 0.1512, 0.1512],
	[SHOULDER_L, WAIST, 0.4318, 0.4318], [SHOULDER_R, WAIST, 0.4318, 0.4318],
	[SHOULDER_L, HEAD, 0.2913, 0.2913], [SHOULDER_R, HEAD, 0.2913, 0.2913], [HEAD, WAIST, 0.50, 0.612],
	[HIP_L, SHOULDER_L, 0.445, 0.530], [HIP_R, SHOULDER_R, 0.445, 0.530], [HIP_L, SHOULDER_R, 0.47, 0.585], [HIP_R, SHOULDER_L, 0.47, 0.585],
	[SHOULDER_L, ELBOW_L, 0.285, 0.285], [ELBOW_L, HAND_L, 0.26, 0.26], [SHOULDER_R, ELBOW_R, 0.285, 0.285], [ELBOW_R, HAND_R, 0.26, 0.26],
	[HIP_L, KNEE_L, 0.44, 0.44], [KNEE_L, FOOT_L, 0.40, 0.40], [HIP_R, KNEE_R, 0.44, 0.44], [KNEE_R, FOOT_R, 0.40, 0.40],
	# What cannot go through something else, or bend further.
	[SHOULDER_L, HAND_L, 0.16, 0.54], [SHOULDER_R, HAND_R, 0.16, 0.54], [HIP_L, FOOT_L, 0.26, 0.835], [HIP_R, FOOT_R, 0.26, 0.835],
	[KNEE_L, KNEE_R, 0.13, 0.62], [FOOT_L, FOOT_R, 0.12, 1.2], [HAND_L, WAIST, 0.19, 9.0], [HAND_R, WAIST, 0.19, 9.0],
	[ELBOW_L, WAIST, 0.20, 9.0], [ELBOW_R, WAIST, 0.20, 9.0], [HAND_L, HEAD, 0.16, 9.0], [HAND_R, HEAD, 0.16, 9.0], [KNEE_L, SHOULDER_L, 0.40, 9.0], [KNEE_R, SHOULDER_R, 0.40, 9.0],
]

static var awake := 0 ## how many move just now
static var _moving: Array[Ragdoll] = [] ## which those are, the first to fall first

var rests := false ## and is left alone until something comes along
var middle := Vector3.ZERO ## of the hips, for the camera
var speed := 0.0 ## of that
var thuds: Array[float] = [] ## how hard it has come down since somebody last looked
var for_good := true ## or they get up again
var node_at := Transform3D.IDENTITY

# What the shader is told besides.
var hand_l := Vector4.ZERO
var hand_r := Vector4.ZERO
var foot_l := Vector4.ZERO
var foot_r := Vector4.ZERO
var chest := Vector4(0, 0, 0, 1)
var head := Vector4(0, 0, 0, 1)

var _p := PackedVector3Array()
var _before := PackedVector3Array() ## where each was a step ago; what it moved since is its speed
var _seen := PackedVector3Array() ## the same, but left as it was, to draw between the two
var _floor := PackedFloat32Array()
var _tall := 1.0
var _time := 0.0
var _still := 0.0
var _over := Vector3.ZERO ## which way they go over if nothing else decides it
var age := 0.0
var _cars: Array[Remote] = []
var spares: Remote = null ## the car they have just been thrown out of
var _next_look := 0
var _counted := false


## `at` is where they stand and how they are turned, `stride` how long their steps are and
## `beat` how far they are with one, `vel` how fast they go.
func _init(at: Transform3D, tall: float, vel: Vector3, stride := 0.0, beat := 0.0) -> void:
	_tall = tall
	var base := Transform3D(at.basis.orthonormalized() * tall, at.origin)
	for k in POINTS:
		var q := STANDS[k]
		var left := k in [ELBOW_L, HAND_L, KNEE_R, FOOT_R] # these go together
		if stride > 0.0 and k >= ELBOW_L:
			var ahead := cos(beat * TAU) * (-1.0 if left else 1.0) * minf(stride, 1.8)
			q.z += ahead * [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.06, 0.06, 0.18, 0.18, 0.13, 0.13, 0.30, 0.30][k]
			if k >= KNEE_L:
				q.y += 0.05 * minf(stride, 1.8)
		_p.append(base * q)
		_floor.append(-1e9)
	_before = _p.duplicate()
	_seen = _p.duplicate()
	for k in POINTS:
		_before[k] -= vel * DT
	middle = (_p[HIP_L] + _p[HIP_R]) * 0.5
	_over = at.basis.orthonormalized() * Vector3(0.3 if absf(at.origin.x) - floorf(absf(at.origin.x)) > 0.5 else -0.3, 0, 0.95)
	_count(true)


func _count(on: bool) -> void:
	if on != _counted:
		_counted = on
		awake += 1 if on else -1
		if on:
			_moving.append(self)
		else:
			_moving.erase(self)


## Whether one more can fall. If there are as many as there may be, the one that has been
## at it for longest comes to rest where it lies. In a crowd that all goes down at once
## there are twice as many for a moment.
static func room() -> bool:
	if awake < MOST[Settings.detail]:
		return true
	for d in _moving:
		if d.age > SETTLES:
			d.rests = true
			d._seen = d._p.duplicate()
			d._count(false)
			return true
	return awake < MOST[Settings.detail] * 2


func let_go() -> void:
	_count(false)


## One of them is somewhere else than it would be when walking.
func put(k: int, at: Vector3) -> void:
	var way := _p[k] - _before[k]
	_p[k] = at
	_seen[k] = at
	_before[k] = at - way


## Something hits it, `high` up as it stood, 0 the feet and 1 the head. All in all it is
## thrown with `how`, but what is hit goes faster than the rest.
func push(how: Vector3, high: float) -> void:
	var share := PackedFloat32Array()
	var all := 0.0
	var low := 1e9
	for k in POINTS:
		low = minf(low, _p[k].y)
	for k in POINTS:
		var off := (_p[k].y - low) / (1.7 * _tall) - high
		share.append(0.4 + 1.3 * exp(-off * off * 9.0))
		all += share[k]
	for k in POINTS:
		_before[k] -= how * DT * share[k] * POINTS / all
	var along := Vector3(how.x, 0, how.z)
	if along.length_squared() > 0.5:
		_over = along.normalized() + _over * 0.25
	_wake()


## Arms and legs go every way, and the whole of it turns: nobody flies like a board.
func flail(how: float) -> void:
	for k in range(ELBOW_L, POINTS):
		_before[k] -= Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * how * DT
	var turns := randf_range(-0.6, 0.6) * how
	_before[SHOULDER_L].y -= turns * DT
	_before[SHOULDER_R].y += turns * DT
	for k: int in [HIP_L, HIP_R, KNEE_L, KNEE_R]:
		_before[k].y -= how * 0.35 * DT


## Something goes off near it.
func blast(at: Vector3, reach: float) -> void:
	var off := middle.distance_to(at)
	if off < reach:
		var share := 1.0 - off / reach
		for k in POINTS:
			_before[k] -= ((_p[k] - at).normalized() * 11.0 + Vector3(0, 4.0, 0)) * share * DT
		_wake()


func _wake() -> void:
	rests = false
	_still = 0.0
	age = minf(age, 2.0)
	_count(true)


# ------------------------------------------------------------ every frame

## Goes on by that much. `to` is where they will get up, if they do, and draws them there.
func step(plan: Island, delta: float, to := Vector3.INF) -> void:
	_next_look -= 1
	if _next_look <= 0:
		_look_for_cars()
	if rests:
		for c in _cars:
			if c.vel.length_squared() > 1.0:
				_wake()
		if rests:
			return
	_time = minf(_time + delta, DT * 4.0)
	while _time >= DT:
		_time -= DT
		_tick(plan, to)
	_tell(_time / DT)


func _look_for_cars() -> void:
	_next_look = 12 if not rests else 40
	_cars.clear()
	for r: Remote in Remote.all.values():
		if r.kind == Protocol.CAR and r.last != null and r.pos.distance_squared_to(middle) < 220.0:
			_cars.append(r)


func _tick(plan: Island, to: Vector3) -> void:
	age += DT
	_seen = _p.duplicate()
	var fastest := 0.0
	var fall := Vector3(0, -GRAVITY * DT * DT, 0)
	var wet := middle.y < Island.WATER_Y + 0.1
	for k in POINTS:
		var way := (_p[k] - _before[k]) * (0.995 if not wet else 0.93)
		fastest = maxf(fastest, way.length_squared())
		_before[k] = _p[k]
		_p[k] += way + (fall if not wet or _p[k].y > Island.WATER_Y - 0.15 else fall * -0.4)
	# Nobody stays sitting on their heels.
	if _p[WAIST].y - minf(_p[FOOT_L].y, _p[FOOT_R].y) > 0.24 and age > 0.1 and fastest < 0.004:
		for k: int in [SHOULDER_L, SHOULDER_R, HEAD, WAIST]:
			_p[k] += _over * 6.0 * DT * DT
	if to != Vector3.INF: # not far from where they get up again
		var off := Vector3(to.x - middle.x, 0, to.z - middle.z)
		var pull := off * minf(0.02 + age * 0.05, 0.12)
		for k in POINTS:
			_p[k] += pull
			_before[k] += pull * 0.9
	for turn in TURNS:
		_tie()
		_joints()
	_meet(plan)
	var now := (_p[HIP_L] + _p[HIP_R]) * 0.5
	speed = now.distance_to(middle) / DT
	middle = now
	_still = _still + DT if fastest < 0.0000035 else 0.0
	if (_still > 0.4 or age > 9.0) and to == Vector3.INF:
		rests = true
		_seen = _p.duplicate()
		_count(false)


func _tie() -> void:
	for t in TIES:
		var a: int = t[0]
		var b: int = t[1]
		var d := _p[b] - _p[a]
		var far := d.length()
		var want := clampf(far, t[2] * _tall, t[3] * _tall)
		if far == want or far < 0.0001:
			continue
		d *= (far - want) / (far * (LIGHT[a] + LIGHT[b]))
		_p[a] += d * LIGHT[a]
		_p[b] -= d * LIGHT[b]


## Which way things bend: the back forward, knees forward, elbows back, and legs hardly
## behind the body.
func _joints() -> void:
	var hips := (_p[HIP_L] + _p[HIP_R]) * 0.5
	var top := (_p[SHOULDER_L] + _p[SHOULDER_R]) * 0.5
	var ahead := (_p[WAIST] - hips).cross(_p[HIP_R] - _p[HIP_L]).normalized()
	var ahead_up := (top - _p[WAIST]).cross(_p[SHOULDER_R] - _p[SHOULDER_L]).normalized()
	var spine := (top - hips).normalized()
	var belly := _p[WAIST] - hips
	belly -= spine * belly.dot(spine)
	var out := belly.dot(ahead) - 0.015
	if out > 0.0:
		_p[WAIST] -= ahead * out * 0.5
		for k: int in [HIP_L, HIP_R, SHOULDER_L, SHOULDER_R]:
			_p[k] += ahead * out * 0.12
	for side in 2:
		var hip := HIP_L + side
		var knee := KNEE_L + side
		var foot := FOOT_L + side
		var back := -(_p[knee] - _p[hip]).dot(ahead) - 0.12 * _tall
		if back > 0.0:
			_p[knee] += ahead * back * 0.5
			_p[hip] -= ahead * back * 0.15
		_bend(hip, knee, foot, ahead + spine * 0.35)
		_bend(SHOULDER_L + side, ELBOW_L + side, HAND_L + side, -ahead_up - spine * 0.5 + (_p[SHOULDER_L + side] - top) * 1.6)


## A joint between two others gives way only towards `pole`.
func _bend(a: int, mid: int, b: int, pole: Vector3) -> void:
	var d := (_p[b] - _p[a]).normalized()
	var o := _p[mid] - _p[a]
	o -= d * o.dot(d)
	var way := pole - d * pole.dot(d)
	var len := way.length()
	if len < 0.05:
		return
	way /= len
	var wrong := -o.dot(way)
	if wrong > 0.0:
		_p[mid] += way * wrong * 0.7
		_p[a] -= way * wrong * 0.15
		_p[b] -= way * wrong * 0.2


## The ground, walls and cars.
func _meet(plan: Island) -> void:
	var hard := 0.0
	var turn := int(age / DT)
	for k in POINTS:
		var r := BIG[k] * _tall
		var p := _p[k]
		if (turn + k) % 3 == 0 or _floor[k] < -1e8 or p.y - r < _floor[k] + 0.3:
			_floor[k] = plan.ground(p.x, p.z, p.y + 0.45).x
		if p.y - r < _floor[k]:
			var way := p - _before[k]
			hard = maxf(hard, -way.y / DT * (1.0 if k <= HEAD else 0.4))
			p.y = _floor[k] + r
			var along := Vector3(way.x, 0, way.z)
			var fast := along.length()
			if fast > 0.00001:
				along *= maxf(1.0 - RUBS * GRAVITY * DT * DT * 1.6 / fast, 0.0) * 0.985
			_p[k] = p
			_before[k] = p - along - Vector3(0, minf(way.y, 0.0) * -0.12, 0)
	if hard > 1.5 and (thuds.is_empty() or thuds[-1] < hard):
		thuds.append(hard)
	for k: int in [HEAD, WAIST, HIP_L, SHOULDER_L, SHOULDER_R, FOOT_L, FOOT_R, HAND_L, HAND_R]:
		if k > HEAD and (turn + k) % 2 == 1:
			continue
		var r := BIG[k] * _tall
		var p := _p[k]
		var out := plan.push_out(p.x, p.z, r, p.y - r * 0.6, p.y + r * 0.6)
		var by := Vector3(out.x - p.x, 0, out.y - p.z)
		if by.length_squared() > 1e-8:
			var top := plan.top_under(p.x, p.z, r * 0.5, p.y + 0.12)
			if top > p.y - r and top < p.y + 0.12: # onto it rather than out to the side
				by = Vector3(0, top + r - p.y, 0)
			_shift(k, by, Vector3.ZERO)
	for c in _cars:
		if c != spares or age > 0.35:
			_meet_car(c)


## A point is where something else is: out of it, and along with that as it rubs.
func _shift(k: int, by: Vector3, vel: Vector3) -> void:
	var n := by.normalized()
	var way := _p[k] - _before[k] - vel * DT
	_p[k] += by
	var into := way.dot(n)
	var along := way - n * into
	_before[k] = _p[k] - vel * DT - along * 0.9 - n * maxf(into, 0.0)


func _meet_car(c: Remote) -> void:
	var m := c.model
	var b := c.shown_basis
	var at := c.pos
	var long := CarDB.HALF_LONG[m]
	var wide := CarDB.HALF_WIDE[m]
	if (middle - at).length_squared() > pow(long + 2.5, 2.0):
		return
	var craft := CarDB.is_craft(m)
	for k in POINTS:
		var r := BIG[k] * _tall
		var q := b.transposed() * (_p[k] - at)
		if craft: # nobody ends up lying on a deck: over the side
			var out := CraftDB.wide_at(m, -q.z) + r - absf(q.x)
			if out > 0.0 and absf(q.z) < long and q.y < CraftDB.tall(m) and q.y > -1.0:
				_shift(k, b.x * minf(out, 0.2) * signf(q.x), c.vel)
			continue
		if absf(q.x) > wide + r or absf(q.z) > long + r or q.y < 0.05:
			continue
		var top := CarShape.top_at(m, clampf((q.z + long) / (2.0 * long), 0.0, 1.0))
		var over := top + r - q.y
		if over <= 0.0:
			continue
		var side := wide + r - absf(q.x)
		var end := long + r - absf(q.z)
		var by: Vector3
		if over < side and over < end + 0.25:
			by = Vector3(0, minf(over, 0.12), 0)
		elif side < end:
			by = Vector3(side * signf(q.x), 0, 0)
		else:
			by = Vector3(0, 0, end * signf(q.z))
		_shift(k, b * by, c.vel)


# ------------------------------------------------------------ what the shader is told

static func _frame(x: Vector3, y: Vector3) -> Basis:
	x = x.normalized()
	var z := x.cross(y).normalized()
	return Basis(x, z.cross(x), z)


static func _four(q: Quaternion) -> Vector4:
	return Vector4(q.x, q.y, q.z, q.w)


func _tell(f: float) -> void:
	var p := PackedVector3Array()
	for k in POINTS:
		p.append(_seen[k].lerp(_p[k], f))
	var hips := (p[HIP_L] + p[HIP_R]) * 0.5
	var top := (p[SHOULDER_L] + p[SHOULDER_R]) * 0.5
	var spine := top - p[WAIST]
	var up := _frame(p[SHOULDER_R] - p[SHOULDER_L], spine)
	# Hips and waist are close together: what the back does steadies which way they face.
	var low := _frame(p[HIP_R] - p[HIP_L], (p[WAIST] - hips).normalized() * 0.7 + spine.normalized() * 0.3)
	node_at = Transform3D(low * _tall, hips - low * Vector3(0, 0.93, 0) * _tall)
	var back := node_at.affine_inverse()
	var turned := low.transposed() * up
	chest = _four(turned.get_rotation_quaternion())
	var neck := (p[HEAD] - top).normalized()
	var nod := Quaternion(up.y, neck) if up.y.dot(neck) > -0.98 else Quaternion.IDENTITY
	head = _four((low.transposed() * Basis(nod) * up).get_rotation_quaternion())
	var knee := Vector3(0, 0.35, -1.0)
	foot_l = _limb(back, p[HIP_L], p[KNEE_L], p[FOOT_L], knee, Vector3.FORWARD)
	foot_r = _limb(back, p[HIP_R], p[KNEE_R], p[FOOT_R], knee, Vector3.FORWARD)
	hand_l = _limb(back, p[SHOULDER_L], p[ELBOW_L], p[HAND_L], turned * Vector3(-0.5, -0.5, 0.7), Vector3.BACK)
	hand_r = _limb(back, p[SHOULDER_R], p[ELBOW_R], p[HAND_R], turned * Vector3(0.5, -0.5, 0.7), Vector3.BACK)


## Where a hand or a foot is, and which way the joint before it points: as an angle about
## the line to it, beginning at `from_`. The shader reckons back the same way.
static func _limb(back: Transform3D, a: Vector3, mid: Vector3, b: Vector3, usual: Vector3, from_: Vector3) -> Vector4:
	a = back * a
	b = back * b
	var o := back * mid - a
	return with_angle(a, b, o + usual.normalized() * 0.03, from_)


static func with_angle(a: Vector3, b: Vector3, o: Vector3, from_: Vector3) -> Vector4:
	var d := (b - a).normalized()
	var u := (from_ - d * from_.dot(d)).normalized()
	return Vector4(b.x, b.y, b.z, atan2(o.dot(d.cross(u)), o.dot(u)))


# ------------------------------------------------------------ and up again

## From how it lies, `t` of the way to standing at `at`.
func get_up(at: Transform3D, t: float) -> void:
	_tell(1.0)
	var lies := node_at.orthonormalized()
	# Over onto the knees first, then up.
	var crouch := Transform3D(at.basis.orthonormalized() * Basis(Vector3.RIGHT, -0.35), at.origin)
	crouch.origin -= crouch.basis * Vector3(0, 0.96, 0) * _tall - Vector3(0, 0.52 * _tall, 0.0)
	var stood := at.orthonormalized()
	var a := smoothstep(0.0, 0.55, t)
	var b := smoothstep(0.45, 1.0, t)
	var place := _between(_between(lies, crouch, a), stood, b)
	node_at = Transform3D(place.basis * _tall, place.origin)
	middle = node_at * Vector3(0, 0.93, 0)
	chest = _mix(chest, _four(Quaternion(Vector3.RIGHT, -0.45)), a, b)
	head = _mix(head, _four(Quaternion(Vector3.RIGHT, 0.1)), a, b)
	var world := func(q: Vector3) -> Vector3: return node_at.affine_inverse() * (at.orthonormalized() * (q * _tall))
	var knee := Vector3(0, 0.3, -1.0)
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		var foot := foot_l if side == 0 else foot_r
		var hand := hand_l if side == 0 else hand_r
		var f := Vector3(foot.x, foot.y, foot.z).lerp(world.call(Vector3(s * 0.11, 0.09, s * 0.08)), a)
		var h := Vector3(hand.x, hand.y, hand.z).lerp(world.call(Vector3(s * 0.24, 0.42, -0.24)), a).lerp(Vector3(s * 0.23, 0.915, -0.04), b)
		var hip := Vector3(s * 0.092, 0.93, 0)
		var sh := Vector3(0, 1.05, 0) + Quaternion(chest.x, chest.y, chest.z, chest.w).normalized() * Vector3(s * 0.185, 0.39, 0)
		var of := with_angle(hip, f, knee, Vector3.FORWARD)
		var oh := with_angle(sh, h, Vector3(s * 0.45, -0.25, 0.85), Vector3.BACK)
		of.w = lerp_angle(foot.w, of.w, a)
		oh.w = lerp_angle(hand.w, oh.w, a)
		if side == 0:
			foot_l = of
			hand_l = oh
		else:
			foot_r = of
			hand_r = oh


static func _between(a: Transform3D, b: Transform3D, t: float) -> Transform3D:
	# The middle of the hips goes straight, and all else round it.
	var q := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), t)
	var mid := (a * Vector3(0, 0.96, 0)).lerp(b * Vector3(0, 0.96, 0), t)
	return Transform3D(Basis(q), mid - q * Vector3(0, 0.96, 0))


static func _mix(from: Vector4, over: Vector4, a: float, b: float) -> Vector4:
	var q := Quaternion(from.x, from.y, from.z, from.w).normalized().slerp(Quaternion(over.x, over.y, over.z, over.w).normalized(), a).slerp(Quaternion.IDENTITY, b)
	return _four(q)
